import AppKit
import EchoLink

/// Drops files at a point on this Mac as a person's drag would: a tiny panel of Echo's own under the point, a left
/// press posted into it that starts a drag of the files, the panel moved aside, a few drags posted around the point and
/// back, and the release there. Whatever is under the point takes them, or doesn't, as it would a person's drop.
///
/// Measured on macOS 27 (`files-drop-spike.md`): a drag started this way from a non-activating panel is carried by
/// posted events, and its end tells a drop taken (copy) from one refused (none), 20 times of 20. Nothing here waits
/// longer than the guard's opening: no drag begun, or no end, in time is a drop not taken.
@MainActor
final class PostedDrop {
  // The panel's side, in points: under the point and nothing more.
  private static let side: CGFloat = 3
  // How long the press has to start the drag: the spike's began at once.
  private static let toBegin = Duration.milliseconds(250)
  // The drags around the point, in points, and the time between them: slower than a hand, so each is seen. The
  // spike's own pacing, which worked, ended every drop within 640 ms; this one takes about 300 ms before the release.
  private static let path: [CGVector] = [
    CGVector(dx: 6, dy: 0), CGVector(dx: 6, dy: 6), CGVector(dx: 0, dy: 6), CGVector(dx: 2, dy: 2), .zero,
  ]
  private static let step = Duration.milliseconds(30)
  // Held over the place before the release, so it sees the drag enter and update.
  private static let hover = Duration.milliseconds(120)
  // How often the drag's state is looked at while waiting, only while a drop runs.
  private static let look = Duration.milliseconds(10)
  // How long the panel has to show at the point: ordered in, it reaches the window server's list a moment later, and a
  // press posted before then goes to the window under it, as it did on macOS 26.2 every time, where the drag never
  // began. The spike that worked waited 300 ms.
  private static let toShow = Duration.milliseconds(300)

  private let opening: DropOpening
  private let hidden: HiddenWindows
  private var began = false
  private var operation: NSDragOperation?

  /// Creates the dropper.
  ///
  /// - Parameters:
  ///   - opening: The guard's opening, which lets the drop's own posted events reach its panel.
  ///   - hidden: Where the panel is left out of the picture.
  init(opening: DropOpening, hidden: HiddenWindows) {
    self.opening = opening
    self.hidden = hidden
  }

  /// Drops files at a point.
  ///
  /// - Parameters:
  ///   - files: The files.
  ///   - point: In global points from the top left.
  /// - Returns: Whether the place there took them.
  func drop(_ files: [URL], at point: CGPoint) async -> Bool {
    guard CGPreflightPostEventAccess(), let source = CGEventSource(stateID: .privateState) else {
      Log.files.notice("The drop wasn't posted: Echo may not post events here")
      return false
    }
    began = false
    operation = nil
    let view = DropSource(files: files)
    let panel = Self.panel(with: view)
    let window = panel.windowNumber
    view.began = { [weak self] in
      self?.began = true
      // The press did its one thing: no other gets in.
      self?.opening.pressed(window: window)
    }
    view.ended = { [weak self] in
      self?.operation = $0
    }
    let area = CGRect(x: point.x - Self.side / 2, y: point.y - Self.side / 2, width: Self.side, height: Self.side)
    hidden.hide(window)
    panel.setFrame(Self.cocoa(area), display: true)
    panel.orderFrontRegardless()
    defer {
      opening.close(window: window)
      panel.orderOut(nil)
      // Only once it is off screen, so no frame of it goes out.
      hidden.unhide(window)
    }
    let ordered = ContinuousClock.now
    await wait(until: ordered + Self.toShow) {
      FrontWindow.at(point, in: ScreenWindows.listed())?.number == UInt32(window)
    }
    guard FrontWindow.at(point, in: ScreenWindows.listed())?.number == UInt32(window) else {
      Log.files.notice("The drop's panel wasn't at the point in \(Self.since(ordered), privacy: .public)")
      return false
    }
    let start = ContinuousClock.now
    let deadline = start + .nanoseconds(Int64(DropOpening.longest))
    opening.open(area, window: window)
    Self.post(.leftMouseDown, at: point, source)
    await wait(until: start + Self.toBegin) { self.began }
    opening.pressed(window: window)
    guard began else {
      Self.post(.leftMouseUp, at: point, source)
      Log.files.notice("The drop's drag didn't begin in \(Self.since(start), privacy: .public)")
      return false
    }
    // Out from under the point, so the place there gets the drop, not the panel.
    panel.setFrameOrigin(Self.aside(from: point))
    for offset in Self.path {
      try? await Task.sleep(for: Self.step)
      Self.post(.leftMouseDragged, at: CGPoint(x: point.x + offset.dx, y: point.y + offset.dy), source)
    }
    try? await Task.sleep(for: Self.hover)
    Self.post(.leftMouseUp, at: point, source)
    await wait(until: deadline) { self.operation != nil }
    let ended = operation.map { "ended taking \($0.rawValue)" } ?? "had no end"
    Log.files.notice("The drop's drag \(ended, privacy: .public) after \(Self.since(start), privacy: .public)")
    return operation.map { !$0.isEmpty } ?? false
  }

  // How long since the press, in whole milliseconds, for the log.
  private static func since(_ start: ContinuousClock.Instant) -> String {
    let taken = ContinuousClock.now - start
    return "\(taken.components.seconds * 1000 + taken.components.attoseconds / 1_000_000_000_000_000) ms"
  }

  // A cancelled task's sleep returns at once, so the wait ends rather than spinning on the main actor.
  private func wait(until deadline: ContinuousClock.Instant, _ done: () -> Bool) async {
    while !done(), !Task.isCancelled, ContinuousClock.now < deadline {
      try? await Task.sleep(for: Self.look)
    }
  }

  private static func panel(with view: DropSource) -> NSPanel {
    let panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: side, height: side),
      styleMask: [.nonactivatingPanel, .borderless],
      backing: .buffered,
      defer: false
    )
    panel.level = .popUpMenu
    panel.isFloatingPanel = true
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = view
    return panel
  }

  // Each event carries Echo's tag, so the guard knows it as Echo's and lets only the drop's own through.
  private static func post(_ type: CGEventType, at point: CGPoint, _ source: CGEventSource) {
    let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
    event?.setIntegerValueField(.eventSourceUserData, value: InputTag.value)
    event?.post(tap: .cgSessionEventTap)
  }

  // A place in AppKit's coordinates, from the bottom left of the first screen.
  private static func cocoa(_ area: CGRect) -> NSRect {
    let height = NSScreen.screens.first?.frame.height ?? 0
    return NSRect(x: area.minX, y: height - area.maxY, width: area.width, height: area.height)
  }

  // The corner of the first screen farthest from the point, in AppKit's coordinates.
  private static func aside(from point: CGPoint) -> NSPoint {
    let frame = NSScreen.screens.first?.frame ?? .zero
    let left = point.x > frame.midX
    let top = point.y > frame.midY
    return NSPoint(x: left ? frame.minX : frame.maxX - side, y: top ? frame.maxY - side : frame.minY)
  }
}
