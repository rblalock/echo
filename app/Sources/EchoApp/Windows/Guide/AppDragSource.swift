import AppKit

/// Echo's icon on the guide, dragged as Finder drags an app: its file URL, so System Settings lists Echo once it lands
/// in a Privacy list. The guide never takes the keyboard, and a press on the icon while System Settings is in front
/// starts the drag without bringing Echo forward.
final class AppDragSource: NSView, NSDraggingSource {
  /// How far the mouse moves, in points, before a press becomes a drag: 3, as AppKit's own controls wait.
  static let threshold: CGFloat = 3
  private let app: URL
  private let image: NSImage
  /// Told whether the person points at the icon, and whether they drag it, so the ghost steps aside and the card dims.
  var busy: @MainActor (_ pointing: Bool, _ dragging: Bool) -> Void = { _, _ in }
  /// Told when a drag ended on something that took it.
  var landed: @MainActor () -> Void = {}
  private var pressedAt: NSPoint?
  private var pointing = false
  private var dragging = false

  /// Creates the icon.
  ///
  /// - Parameters:
  ///   - app: The app dragged: this copy of Echo.
  ///   - label: What VoiceOver calls it.
  ///   - help: The tooltip, which VoiceOver reads too.
  init(app: URL, label: String, help: String) {
    self.app = app
    image = NSWorkspace.shared.icon(forFile: app.path(percentEncoded: false))
    super.init(frame: .zero)
    toolTip = help
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityLabel(label)
    setAccessibilityHelp(help)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  // A press here drags the icon, never the card.
  override var mouseDownCanMoveWindow: Bool {
    false
  }

  // The first press, with System Settings in front, is already a drag, and System Settings stays in front.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool {
    true
  }

  override func draw(_ dirtyRect: NSRect) {
    image.draw(in: bounds)
  }

  // An open hand over the icon, as over anything that drags. macOS shows cursor rects in the key window only, and the
  // card never is one, so the hand is also set as the pointer comes over it.
  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .openHand)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas {
      removeTrackingArea(area)
    }
    addTrackingArea(
      NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
    )
  }

  override func mouseEntered(with event: NSEvent) {
    NSCursor.openHand.set()
    pointing = true
    busy(pointing, dragging)
  }

  override func mouseExited(with event: NSEvent) {
    NSCursor.arrow.set()
    pointing = false
    busy(pointing, dragging)
  }

  override func mouseDown(with event: NSEvent) {
    NSApplication.shared.preventWindowOrdering()
    pressedAt = convert(event.locationInWindow, from: nil)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let pressedAt else {
      return
    }
    let at = convert(event.locationInWindow, from: nil)
    guard hypot(at.x - pressedAt.x, at.y - pressedAt.y) >= Self.threshold else {
      return
    }
    self.pressedAt = nil
    let item = NSDraggingItem(pasteboardWriter: app as NSURL)
    item.setDraggingFrame(bounds, contents: image)
    let session = beginDraggingSession(with: [item], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = true
  }

  override func mouseUp(with event: NSEvent) {
    pressedAt = nil
  }

  // Copied into another app, as Finder copies an app into a list; never dropped inside Echo.
  func draggingSession(
    _ session: NSDraggingSession,
    sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    context == .outsideApplication ? .copy : []
  }

  func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
    dragging = true
    busy(pointing, dragging)
  }

  // No pointer moves reach the icon during a drag, so it is taken as away from the icon until it comes back.
  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    dragging = false
    pointing = false
    busy(pointing, dragging)
    if !operation.isEmpty {
      landed()
    }
  }
}
