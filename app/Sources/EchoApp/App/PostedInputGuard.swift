import AppKit
import CoreGraphics
import EchoHost
import EchoLink

/// While this Mac is shared, drops every event Echo posted for a viewer that reaches Echo's own windows, so a viewer
/// can never click or type into them, such as to allow another Mac or to choose what new Macs may do. Off otherwise,
/// so the person's own events are never looked at. Each click it drops is told, so Echo can say why nothing happened.
///
/// One opening, ``DropOpening``: while a drop Echo began itself runs, its own one press into its drop panel's window,
/// and the drags and release that carry the drag the panel starts, pass for at most a second.
///
/// Two layers: a local monitor for events AppKit dispatches, and a tap on Echo's own process for the ones a menu, a
/// pop-up or a held control reads in its own tracking loop, which no monitor sees. The tap needs Accessibility,
/// which posting needs too: while the guard is on, every Accessibility change makes a missing or dead tap again, tried
/// for a moment as trust can follow the notice, and so does each time the guard is set again.
final class PostedInputGuard {
  nonisolated enum Decision: Equatable, Sendable {
    case pass
    case drop
    case resume
  }

  private let clicked: (CGPoint) -> Void
  // Read from the tap's callback, on the main thread, and from the monitor.
  nonisolated private let opening: DropOpening
  private var monitor: Any?
  private var accessibility: (any NSObjectProtocol)?
  private var rearming: Task<Void, Never>?
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?

  /// Creates the guard, off.
  ///
  /// - Parameters:
  ///   - opening: The one way posted events reach Echo: its own drop, while it runs.
  ///   - clicked: Told where each click it drops was, as Quartz gives it.
  init(opening: DropOpening, clicked: @escaping (CGPoint) -> Void) {
    self.opening = opening
    self.clicked = clicked
  }

  isolated deinit {
    set(false)
  }

  /// Starts or stops dropping them; set again while on, it makes the tap if it is still missing.
  ///
  /// - Parameter on: Whether this Mac is shared.
  func set(_ on: Bool) {
    if on {
      if monitor == nil {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .any) { [weak self, opening] event in
          // AppKit names the window each event goes to, so here the drop's press must reach its panel's.
          guard let quartz = event.cgEvent,
            Self.decide(quartz.type, quartz, window: event.windowNumber, opening: opening) == .drop
          else {
            return event
          }
          self?.dropped(quartz.type, at: quartz.location)
          return nil
        }
      }
      startTap()
      awaitAccessibility()
    } else {
      if let monitor {
        NSEvent.removeMonitor(monitor)
      }
      monitor = nil
      stopTap()
      stopAwaiting()
    }
  }

  // While the guard is on, Accessibility turned on, off and on again, which can be mid-session, makes the tap anew.
  private func awaitAccessibility() {
    guard accessibility == nil else {
      return
    }
    accessibility = DistributedNotificationCenter.default()
      .addObserver(forName: .accessibilityChanged, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.rearm() }
      }
  }

  private func rearm() {
    rearming?.cancel()
    // Unstructured: a few tries a moment apart, cancelled when the guard goes off or the next change comes.
    rearming = Task { [weak self] in
      for _ in 0..<AccessibilityNotice.tries {
        guard let self, !Task.isCancelled else {
          return
        }
        if let tap = self.tap, !CGEvent.tapIsEnabled(tap: tap) {
          self.stopTap()
        }
        self.startTap()
        if self.tap != nil {
          return
        }
        try? await Task.sleep(for: AccessibilityNotice.every)
      }
    }
  }

  private func stopAwaiting() {
    rearming?.cancel()
    rearming = nil
    if let accessibility {
      DistributedNotificationCenter.default()
        .removeObserver(accessibility)
    }
    accessibility = nil
  }

  /// What to do with an event on its way into Echo.
  ///
  /// - Parameters:
  ///   - type: Its type, as the tap gives it.
  ///   - event: The event.
  ///   - window: The window it goes to, by number; nil where that isn't told.
  ///   - opening: The drop under way, whose own events pass.
  /// - Returns: Pass it, drop it as one Echo posted, or turn the tap back on after macOS turned it off.
  nonisolated static func decide(
    _ type: CGEventType,
    _ event: CGEvent,
    window: Int?,
    opening: DropOpening
  ) -> Decision {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
      .resume
    default:
      event.getIntegerValueField(.eventSourceUserData) != InputTag.value
        || opening.admits(type, at: event.location, window: window) ? .pass : .drop
    }
  }

  /// The window a mouse event reaching the tap goes to, as the window server tells it; nil when it doesn't.
  ///
  /// - Parameter event: The event.
  /// - Returns: The window's number, or nil.
  nonisolated static func window(of event: CGEvent) -> Int? {
    let number = event.getIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent)
    return number > 0 ? Int(number) : nil
  }

  /// Whether a dropped event of this type is told: a click, not a key, a move or a click's release.
  ///
  /// - Parameter type: Its type.
  /// - Returns: Whether it is a click.
  nonisolated static func tells(_ type: CGEventType) -> Bool {
    switch type {
    case .leftMouseDown, .rightMouseDown, .otherMouseDown:
      true
    default:
      false
    }
  }

  private func dropped(_ type: CGEventType, at location: CGPoint) {
    guard Self.tells(type) else {
      return
    }
    // Unstructured: a hop on the main actor that runs to its end on its own, so the tap's callback returns before the
    // note asks the window server anything; macOS turns a slow tap off, and until it is resumed posted events pass.
    Task { [weak self] in
      self?.clicked(location)
    }
  }

  private func startTap() {
    guard tap == nil else {
      return
    }
    // Unsafe: the tap is handed this object without retaining it; `stopTap()`, which the deinit calls, removes the tap
    // before the object goes.
    let me = unsafe Unmanaged.passUnretained(self)
      .toOpaque()
    guard
      let tap = unsafe CGEvent.tapCreateForPid(
        pid: ProcessInfo.processInfo.processIdentifier,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: CGEventMask.max,
        callback: { _, type, event, info in
          // The tap is on the main run loop, so this runs on the main thread.
          guard let info = unsafe info else {
            return unsafe Unmanaged.passUnretained(event)
          }
          let guarding = unsafe Unmanaged<PostedInputGuard>.fromOpaque(info)
            .takeUnretainedValue()
          let window = PostedInputGuard.window(of: event)
          switch PostedInputGuard.decide(type, event, window: window, opening: guarding.opening) {
          case .pass:
            return unsafe Unmanaged.passUnretained(event)
          case .drop:
            let location = event.location
            MainActor.assumeIsolated { guarding.dropped(type, at: location) }
            return nil
          case .resume:
            MainActor.assumeIsolated { guarding.resume() }
            return unsafe Unmanaged.passUnretained(event)
          }
        },
        userInfo: me
      )
    else {
      Log.input.notice("No tap on Echo's own events yet: Accessibility is off")
      return
    }
    let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    self.tap = tap
    self.source = source
  }

  private func stopTap() {
    if let tap {
      CGEvent.tapEnable(tap: tap, enable: false)
      CFMachPortInvalidate(tap)
    }
    if let source {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
    }
    tap = nil
    source = nil
  }

  // macOS turns a slow tap off; it is turned back on rather than let posted events through.
  private func resume() {
    if let tap {
      CGEvent.tapEnable(tap: tap, enable: true)
    }
  }
}
