import AppKit
import EchoViewer
import EchoWire
import Metal
import QuartzCore

/// The view the shared Mac's picture is drawn in: backed by a `CAMetalLayer` whose drawable follows its pixels, and
/// the place the person's pointer, clicks, scrolls and keys are taken from while its window is key.
final class PictureView: NSView {
  // One on screen, one on its way to it and one being drawn: pictures go a refresh apart without waiting for the last
  // to land (`PresentPacing`), so a third keeps drawing from blocking on the layer.
  private static let drawables = 3

  let metalLayer = CAMetalLayer()
  /// Where the input goes.
  var input: ViewerInput?
  /// The shortcut that takes control and gives it back, as the person has it now, which stays this Mac's.
  var shortcut: () -> ControlShortcut = { .standard }
  /// Called on the control shortcut, to take control or give it back.
  var onToggle: () -> Void = {}
  /// Whether input is taken: only while controlling with the window key.
  var isTakingInput = false {
    didSet {
      if !isTakingInput {
        stopGliding()
        drag.interrupt()
      }
    }
  }
  /// Called when the person clicks the picture, or types, while only watching: Control shows where control is.
  var onWatchingInput: () -> Void = {}
  /// Whether the picture is at 100%, larger than its scroll view: near an edge while controlling, it moves.
  var isScrolling = false {
    didSet {
      if !isScrolling {
        stopGliding()
      }
    }
  }
  /// The other display's shape, which input maps to; at Fit the view is given that shape, so no bars are drawn.
  var shape = CGSize.zero
  /// Called as files are dragged over the view, with whether they are over the picture itself; answers whether they
  /// would go there if let go. Only the kinds of what is dragged are looked at, never the files.
  var onDragging: (Bool) -> Bool = { _ in false }
  /// Called when the drag leaves the view or ends.
  var onDragEnded: () -> Void = {}
  /// Called with what was let go on the picture and where, as a pointer's place.
  var onDrop: (_ pasteboard: NSPasteboard, _ x: UInt16, _ y: UInt16) -> Void = { _, _, _ in }
  /// The window the view is in, where a drag out of the picture maps the screen: AppKit's own reference is unsafe to
  /// read.
  weak var hostWindow: NSWindow?

  // Where the picture is drawn, as the renderer letterboxes it.
  private var area: CGRect {
    InputMapping.picture(of: shape, in: bounds)
  }

  // At 100% while controlling, the picture glides when the pointer is within this of the visible part's edge, faster
  // the deeper it is, up to this speed in points a second.
  private static let edge: CGFloat = 24
  private static let fastest: CGFloat = 1200

  // How deep into each edge band the pointer is, from -1 to 1 on each axis, and the link that moves the picture.
  private var depth = CGVector.zero
  private var gliding: CADisplayLink?
  // Where the pointer last was, in the window: still while the picture glides under it, so its place on the picture
  // follows the glide.
  private var pointerInWindow: CGPoint?
  // The control shortcut's key, from its press to its key up, which never goes to the other Mac.
  private var shortcutHeld: UInt16?
  // A press carried out of the picture, and the drag here that may take over from it.
  private let drag = PictureDrag()

  override init(frame: NSRect) {
    super.init(frame: frame)
    metalLayer.device = MTLCreateSystemDefaultDevice()
    metalLayer.pixelFormat = .bgra8Unorm
    metalLayer.framebufferOnly = true
    metalLayer.maximumDrawableCount = Self.drawables
    metalLayer.colorspace = NSColorSpace.sRGB.cgColorSpace
    metalLayer.backgroundColor = NSColor.black.cgColor
    // While the view changes size, as the window is resized, the last picture keeps its own shape until the next is
    // drawn, rather than stretching.
    metalLayer.contentsGravity = .resizeAspect
    wantsLayer = true
    layerContentsPlacement = .scaleProportionallyToFit
    let promised = NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
    registerForDraggedTypes([.fileURL] + promised)
    drag.send = { [weak self] in self?.input?.input($0) }
    drag.onPicture = { [weak self] in self?.place(onScreen: $0) }
  }

  /// The shared Mac offered what its drag carries, as the press left the picture: a drag of it begins here, if the
  /// press is still held and out of the picture.
  ///
  /// - Parameters:
  ///   - offered: The drag offered.
  ///   - start: Starts the fetch once a place on this Mac takes the drop.
  func drag(_ offered: DragOffered, start: @escaping @Sendable (DragDelivery) -> Void) {
    drag.offered(offered, from: self, start: start)
  }

  /// The visit is being left: a drag out of the picture ends there now, before everything is let go.
  func endDrag() {
    drag.interrupt()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  /// The view's size in pixels.
  var pixels: CGSize {
    convertToBacking(bounds).size
  }

  override var acceptsFirstResponder: Bool {
    true
  }

  override func makeBackingLayer() -> CALayer {
    metalLayer
  }

  override func layout() {
    super.layout()
    metalLayer.drawableSize = pixels
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    metalLayer.contentsScale = convertToBacking(NSSize(width: 1, height: 1)).width
    metalLayer.drawableSize = pixels
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas {
      removeTrackingArea(area)
    }
    let options: NSTrackingArea.Options = [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
    addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self))
  }

  override func mouseMoved(with event: NSEvent) {
    move(event)
  }

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragged(sender)
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragged(sender)
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    onDragEnded()
  }

  override func draggingEnded(_ sender: any NSDraggingInfo) {
    onDragEnded()
  }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    let point = convert(sender.draggingLocation, from: nil)
    guard sender.draggingSource == nil, area.contains(point), onDragging(true) else {
      return false
    }
    let (x, y) = InputMapping.position(point, in: area)
    onDrop(sender.draggingPasteboard, x, y)
    return true
  }

  // A drag Echo itself began, as the drop it posts for a Mac viewing this one, never goes on to a third Mac.
  private func dragged(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard sender.draggingSource == nil else {
      return []
    }
    return onDragging(area.contains(convert(sender.draggingLocation, from: nil))) ? .copy : []
  }

  override func mouseExited(with event: NSEvent) {
    stopGliding()
  }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)
    if newWindow == nil {
      stopGliding()
    }
  }

  override func mouseDragged(with event: NSEvent) {
    move(event)
    if isTakingInput {
      drag.moved(event, at: convert(event.locationInWindow, from: nil), picture: area.intersection(visibleRect))
    }
  }

  override func rightMouseDragged(with event: NSEvent) {
    move(event)
  }

  override func otherMouseDragged(with event: NSEvent) {
    move(event)
  }

  override func mouseDown(with event: NSEvent) {
    guard isTakingInput else {
      onWatchingInput()
      return
    }
    drag.pressed(onPicture: area.contains(convert(event.locationInWindow, from: nil)))
    click(event, down: true)
  }

  override func mouseUp(with event: NSEvent) {
    // A drag here that carries the press lets the button go there itself, as it ends.
    guard !drag.released() else {
      return
    }
    click(event, down: false)
  }

  override func rightMouseDown(with event: NSEvent) {
    click(event, down: true)
  }

  override func rightMouseUp(with event: NSEvent) {
    click(event, down: false)
  }

  override func otherMouseDown(with event: NSEvent) {
    click(event, down: true)
  }

  override func otherMouseUp(with event: NSEvent) {
    click(event, down: false)
  }

  override func scrollWheel(with event: NSEvent) {
    // Watching at 100%, the wheel moves the picture here.
    guard isTakingInput else {
      super.scrollWheel(with: event)
      return
    }
    send(
      .scroll(
        InputMapping.scroll(
          dx: event.scrollingDeltaX,
          dy: event.scrollingDeltaY,
          precise: event.hasPreciseScrollingDeltas,
          phase: event.phase,
          momentum: event.momentumPhase
        )
      )
    )
  }

  override func keyDown(with event: NSEvent) {
    if takesShortcut(event) {
      return
    }
    guard isTakingInput else {
      onWatchingInput()
      return
    }
    key(event, down: true)
  }

  override func keyUp(with event: NSEvent) {
    key(event, down: false)
  }

  override func flagsChanged(with event: NSEvent) {
    if let key = InputMapping.modifierKey(code: event.keyCode, flags: event.modifierFlags) {
      send(.key(key))
    }
  }

  // Shortcuts reach the key window's views before the menu; while controlling they go to the shared Mac, all but the
  // control shortcut, which takes control or gives it back here, by its key's place, so the menu only shows it.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.type == .keyDown else {
      return false
    }
    if takesShortcut(event) {
      return true
    }
    guard isTakingInput else {
      return false
    }
    if InputMapping.isPaste(event.characters(byApplyingModifiers: .command), event.modifierFlags),
      let key = InputMapping.key(code: event.keyCode, down: true, flags: event.modifierFlags)
    {
      input?.paste(key)
    } else {
      key(event, down: true)
    }
    return true
  }

  /// Sends a key going up that AppKit holds back from the view while ⌘ is down.
  ///
  /// - Parameter event: A key up event.
  func keyUpWithCommand(_ event: NSEvent) {
    key(event, down: false)
  }

  private func move(_ event: NSEvent) {
    pointerInWindow = event.locationInWindow
    let point = convert(event.locationInWindow, from: nil)
    if isScrolling, isTakingInput {
      follow(point)
    }
    sendPointer(at: point)
  }

  private func sendPointer(at point: CGPoint) {
    if let pointer = InputMapping.move(to: point, in: area, pressed: NSEvent.pressedMouseButtons) {
      send(.pointer(pointer))
    }
  }

  // At 100% the picture moves by itself while the pointer rests near the visible part's edge, as long as it stays
  // there, on the screen's own refresh.
  private func follow(_ point: CGPoint) {
    let shown = visibleRect
    depth = CGVector(
      dx: Self.depth(point.x, shown.minX, shown.maxX),
      dy: Self.depth(point.y, shown.minY, shown.maxY)
    )
    if depth == .zero {
      stopGliding()
    } else if gliding == nil {
      gliding = displayLink(target: self, selector: #selector(glide))
      gliding?.add(to: .main, forMode: .common)
    }
  }

  // How deep into the band at either end `value` is: -1 at the low edge, 1 at the high, 0 outside both bands.
  private static func depth(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
    if value > high - edge {
      return min(1, (value - (high - edge)) / edge)
    }
    if value < low + edge {
      return -min(1, (low + edge - value) / edge)
    }
    return 0
  }

  @objc private func glide(_ link: CADisplayLink) {
    guard isScrolling, isTakingInput else {
      stopGliding()
      return
    }
    let step = CGFloat(link.targetTimestamp - link.timestamp) * Self.fastest
    let before = visibleRect
    var shown = before
    shown.origin.x += step * depth.dx * abs(depth.dx)
    shown.origin.y += step * depth.dy * abs(depth.dy)
    scrollToVisible(shown)
    // At the picture's edge there is nowhere left to go.
    guard visibleRect != before else {
      stopGliding()
      return
    }
    if let pointerInWindow {
      sendPointer(at: convert(pointerInWindow, from: nil))
    }
  }

  private func stopGliding() {
    gliding?.invalidate()
    gliding = nil
  }

  private func click(_ event: NSEvent, down: Bool) {
    let point = convert(event.locationInWindow, from: nil)
    // A press on the bars around a letterboxed picture isn't the other Mac's; its release always goes, in case.
    guard !down || area.contains(point) else {
      return
    }
    let (x, y) = InputMapping.position(point, in: area)
    let count = UInt8(clamping: max(1, event.clickCount))
    if let click = Click(button: InputMapping.button(event.buttonNumber), down: down, count: count, x: x, y: y) {
      send(.click(click))
    }
  }

  private func key(_ event: NSEvent, down: Bool) {
    // The shortcut's repeats and key up, however its modifiers went, stay here; a fresh press of its key is its own.
    if event.keyCode == shortcutHeld {
      if down, event.isARepeat {
        return
      }
      shortcutHeld = nil
      guard down else {
        return
      }
    }
    if let key = InputMapping.key(code: event.keyCode, down: down, flags: event.modifierFlags) {
      send(.key(key))
    }
  }

  // Whether `event` is the control shortcut going down: it switches control once, however long it is held, and its
  // key is noted so its key up never goes to the other Mac.
  private func takesShortcut(_ event: NSEvent) -> Bool {
    let shortcut = shortcut()
    guard shortcut.matches(event.keyCode, InputMapping.modifiers(event.modifierFlags)) else {
      return false
    }
    shortcutHeld = event.keyCode
    if !event.isARepeat {
      onToggle()
    }
    return true
  }

  // Where a point on the screen is on the other Mac's display, when it is over the part of the picture that can be
  // seen, in this window and with no other window over it there.
  private func place(onScreen point: NSPoint) -> (x: UInt16, y: UInt16)? {
    guard let hostWindow, NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == hostWindow.windowNumber
    else {
      return nil
    }
    let inView = convert(hostWindow.convertPoint(fromScreen: point), from: nil)
    let seen = area.intersection(visibleRect)
    return seen.contains(inView) ? InputMapping.position(inView, in: area) : nil
  }

  private func send(_ message: InputMessage) {
    if isTakingInput {
      input?.input(message)
    }
  }
}
