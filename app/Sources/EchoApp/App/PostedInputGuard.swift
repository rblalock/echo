import AppKit
import CoreGraphics
import EchoLink

/// While this Mac is shared, drops every event Echo posted for a viewer that reaches Echo's own windows, so a viewer
/// can never click or type into them, such as to allow another Mac or to choose what new Macs may do. Off otherwise,
/// so the person's own events are never looked at.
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

  // Posted by macOS whenever an app's Accessibility permission changes.
  private static let accessibilityChanged = Notification.Name("com.apple.accessibility.api")

  // How often, and how many times, a tap is tried after Accessibility changes: trust can follow the notice by a moment.
  private static let rearmEvery = Duration.milliseconds(250)
  private static let rearmTries = 8

  private var monitor: Any?
  private var accessibility: (any NSObjectProtocol)?
  private var rearming: Task<Void, Never>?
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?

  /// Starts or stops dropping them; set again while on, it makes the tap if it is still missing.
  ///
  /// - Parameter on: Whether this Mac is shared.
  func set(_ on: Bool) {
    if on {
      if monitor == nil {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .any) { event in
          event.cgEvent.map { Self.decide(.null, $0) == .drop } == true ? nil : event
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
      .addObserver(forName: Self.accessibilityChanged, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.rearm() }
      }
  }

  private func rearm() {
    rearming?.cancel()
    // Unstructured: a few tries a moment apart, cancelled when the guard goes off or the next change comes.
    rearming = Task { [weak self] in
      for _ in 0..<Self.rearmTries {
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
        try? await Task.sleep(for: Self.rearmEvery)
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
  /// - Returns: Pass it, drop it as one Echo posted, or turn the tap back on after macOS turned it off.
  nonisolated static func decide(_ type: CGEventType, _ event: CGEvent) -> Decision {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
      .resume
    default:
      event.getIntegerValueField(.eventSourceUserData) == InputTag.value ? .drop : .pass
    }
  }

  private func startTap() {
    guard tap == nil else {
      return
    }
    // Unsafe: the tap is handed this object without retaining it; `stopTap()` removes the tap before the object goes.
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
          switch PostedInputGuard.decide(type, event) {
          case .pass:
            return unsafe Unmanaged.passUnretained(event)
          case .drop:
            return nil
          case .resume:
            if let info = unsafe info {
              let guarding = unsafe Unmanaged<PostedInputGuard>.fromOpaque(info)
                .takeUnretainedValue()
              MainActor.assumeIsolated { guarding.resume() }
            }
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
