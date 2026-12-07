import AppKit
import EchoHost
import EchoUI
import EchoViewer
import EchoWire
import SwiftUI

/// The other Mac's picture and what sits on it, shown on the main window's card: the picture in its scroll view, at
/// Fit in the display's shape or one pixel per pixel, its corners rounded in a window; the solid overlay and the
/// transfer card over it. One pane lives as long as the app and serves each visit in turn; between visits it is hidden,
/// and while one shows, the window it is in is left out of the picture this Mac shares.
final class PicturePane: NSView {
  private let picture = PictureView()
  private let scroller = NSScrollView()
  // Made with the first visit's chrome, as it has nothing to draw before.
  private var overlay: PassThroughHostingView<ViewerOverlay>?
  private let card = CornerCardView()
  private let preferences: Preferences
  private let leftOut: LeftOutWindow
  private lazy var input = PaneInput(picture: picture, preferences: preferences) { [weak self] in
    self?.events.event(.toggleControl)
  }
  private var report = ViewportReport()
  private var chrome: ViewerChromeState?
  /// Called as the picture's card comes, goes or moves, so a card of the window's own stands clear of it.
  var cardMoved: () -> Void = {}

  /// Where the picture's card stands in `view`, while one shows there.
  ///
  /// - Parameter view: A view the pane is in.
  /// - Returns: The card's frame in it, or nil while no card shows.
  func cardFrame(in view: NSView) -> CGRect? {
    guard card.isShown, !isHiddenOrHasHiddenAncestor, isDescendant(of: view) else { return nil }
    return convert(card.cardFrame, to: view)
  }
  private var covered = false
  // Whether the stage takes the screen: the picture on black, its corners square.
  private var takesScreen = false
  private var scale = ViewerScale.fit
  // What was drawn last, so an update that changes nothing draws nothing.
  private var drawn: (chrome: ViewerChromeState, note: Bool, corner: CGFloat)?
  private var noteSeen = false
  private var noteShown = false
  private var noteTimer: Task<Void, Never>?

  /// The display shown, once known, until the visit ends.
  private(set) var display: DisplayInfo?

  /// The display shown while its picture is at Fit, the window's shape then being the display's.
  var displayAtFit: DisplayInfo? {
    scale == .fit ? display : nil
  }

  /// Whoever runs the visits shown here.
  var events = PaneEvents.none {
    didSet {
      picture.onDragging = events.dragging
      picture.onDragEnded = events.dragEnded
      picture.onDrop = events.dropped
      picture.onWatchingInput = events.watchingInput
    }
  }

  /// Called as a display of a new shape arrives at Fit, before the picture's size is told: a window grows to its shape,
  /// telling the size it goes to ahead (``tellAhead(room:)``) and holding the rest meanwhile; full screen keeps its
  /// room.
  var reshaped: (DisplayInfo) -> Void = { _ in }
  /// Called once a visit here ended, its picture gone: the window goes back to the frame it had before the visit.
  var ended: () -> Void = {}
  /// Called as control starts or stops reaching the other Mac: in full screen the screen's edges follow it.
  var controlChanged: () -> Void {
    get { input.controlChanged }
    set { input.controlChanged = newValue }
  }

  /// Whether the person's input goes to the other Mac now.
  var isControlling: Bool {
    input.controlling
  }

  /// The window the pane is in, which routing asks whether it is key. Kept here, as AppKit's own reference from a view
  /// to its window is unsafe to read.
  weak var hostWindow: NSWindow? {
    didSet {
      input.window = hostWindow
      picture.hostWindow = hostWindow
    }
  }

  /// The layer the picture is drawn into.
  var metalLayer: CAMetalLayer {
    picture.metalLayer
  }

  /// Creates the pane, hidden.
  ///
  /// - Parameters:
  ///   - preferences: Whether system shortcuts go to the other Mac.
  ///   - leftOut: Where the window showing a visit is left out of the picture this Mac shares.
  init(preferences: Preferences, leftOut: HiddenWindows) {
    self.preferences = preferences
    self.leftOut = LeftOutWindow(leftOut)
    super.init(frame: .zero)
    scroller.contentView = CenteringClipView()
    scroller.documentView = picture
    scroller.hasHorizontalScroller = true
    scroller.hasVerticalScroller = true
    scroller.autohidesScrollers = true
    scroller.wantsLayer = true
    // The pane does its own geometry: a title bar over it never insets the picture, nor moves it under the pointer.
    scroller.automaticallyAdjustsContentInsets = false
    addSubview(scroller)
    addSubview(card)
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  /// A visit begins here: the window is left out of the picture this Mac shares before the pane shows, everything of
  /// the last visit is forgotten, and input goes through `input`. Whoever starts a visit calls this once.
  ///
  /// - Parameter input: Where the visit's input goes.
  func begin(_ input: ViewerInput) {
    leftOut.leaveOut(hostWindow)
    report.newVisit()
    display = nil
    chrome = nil
    covered = false
    scale = .fit
    picture.isScrolling = false
    drawn = nil
    noteSeen = false
    noteShown = false
    card.show(nil, primary: {}, cancel: {})
    self.input.begin(input)
    isHidden = false
    needsLayout = true
  }

  /// The visit here ended: input stops, the pane hides, and only once the screen shows it hidden is the window back in
  /// the picture this Mac shares (``LeftOutWindow``). Its last picture stays in the layer, hidden: the next visit's
  /// picture shows only once it has drawn its own (``ViewerPresenter``). The layer's contents are never set here, as a
  /// Metal layer whose contents were set by hand shows no drawable presented to it after.
  func end() {
    input.end()
    chrome = nil
    display = nil
    noteTimer?.cancel()
    isHidden = true
    CATransaction.flush()
    cardMoved()
    ended()
    leftOut.putBack()
  }

  /// Routes input again, as the window became key or stopped being key.
  func route() {
    input.route()
  }

  /// Whether the sidebar or the switch prompt is over the picture, or the window is changing Space: nothing goes to the
  /// other Mac meanwhile.
  ///
  /// - Parameter covered: Whether something is over the picture.
  func cover(_ covered: Bool) {
    guard covered != self.covered else {
      return
    }
    self.covered = covered
    if let chrome {
      input.route(chrome, covered: covered)
    }
  }

  /// Whether the stage takes the screen, where the picture stands on black with square corners, at Fit and at 100%.
  ///
  /// - Parameter takes: Whether it does.
  func takeScreen(_ takes: Bool) {
    guard takes != takesScreen else {
      return
    }
    takesScreen = takes
    needsLayout = true
    if let chrome {
      apply(chrome)
    }
  }

  /// Takes the display shown: the picture's shape, for input, Fit and the viewport, which is reported if it changed.
  ///
  /// - Parameter display: The display.
  func show(display: DisplayInfo) {
    let reshaped = self.display?.pixelWidth != display.pixelWidth || self.display?.pixelHeight != display.pixelHeight
    self.display = display
    picture.shape = CGSize(width: Int(display.pixelWidth), height: Int(display.pixelHeight))
    if reshaped, scale == .actual {
      sizeActual()
    } else if reshaped {
      self.reshaped(display)
    }
    relayOut()
  }

  /// Fit, or one of the other Mac's pixels per pixel here, with the picture scrolling and opening at its top left,
  /// where its menu bar is; the viewport is reported if it changed.
  ///
  /// - Parameter scale: The scale.
  func show(scale: ViewerScale) {
    self.scale = scale
    picture.isScrolling = scale == .actual
    if scale == .actual {
      sizeActual()
    }
    relayOut()
  }

  /// The shared Mac offered what its drag carries, as the press left the picture: a drag of it begins here, if the
  /// press is still out of the picture.
  ///
  /// - Parameters:
  ///   - offered: The drag offered.
  ///   - start: Starts the fetch once a place on this Mac takes the drop.
  func drag(_ offered: DragOffered, start: @escaping @Sendable (DragDelivery) -> Void) {
    picture.drag(offered, start: start)
  }

  /// The visit is being left: a drag out of the picture ends there now, before everything is let go.
  func endDrag() {
    picture.endDrag()
  }

  /// A new session knows no size yet: the next report sends the size, whatever it is.
  func newSession() {
    report.newSession()
  }

  /// Asks the other Mac for the picture again at the size it shows now, which starts it afresh there; during a resize,
  /// once it ends, at the size it went to.
  func askForPicture() {
    report.ask()
    reportViewport()
  }

  /// Draws the overlay and the card, and routes input for the chrome's mode. The control note shows the first time
  /// control begins in a visit, and each time while the picture has the screen.
  ///
  /// - Parameter chrome: What to draw.
  func apply(_ chrome: ViewerChromeState) {
    let wasControlling = self.chrome.map { $0.mode == .controlling && $0.hasPicture } ?? false
    self.chrome = chrome
    let nowControlling = chrome.mode == .controlling && chrome.hasPicture
    // Once a visit in a window, where the ring then says it; each time while the picture has the screen, where the
    // note is the only words left.
    if nowControlling, !wasControlling, !noteSeen || takesScreen {
      showControlNote()
    }
    input.route(chrome, covered: covered)
    let note = noteShown && nowControlling
    if let drawn, drawn.chrome == chrome, drawn.note == note, drawn.corner == corner {
      return
    }
    drawn = (chrome, note, corner)
    card.show(chrome.transfer) { [weak self] in
      self?.events.event(.bringFiles)
    } cancel: { [weak self] in
      self?.events.event(.cancelTransfer)
    }
    cardMoved()
    if chrome.transfer != nil {
      needsLayout = true
    }
    showOverlay(ViewerOverlay(state: chrome, showsControlNote: note, corner: corner))
  }

  override func layout() {
    super.layout()
    scroller.frame = bounds
    let area = scale == .fit ? PictureFit.frame(display: picture.shape, in: scroller.contentSize) : bounds
    if scale == .fit {
      // The clip view centres a picture smaller than it.
      picture.frame = NSRect(origin: .zero, size: area.size)
    }
    overlay?.frame = area
    placeCard(in: area)
    roundCorners()
    if !inLiveResize {
      reportViewport()
    }
  }

  override func viewWillStartLiveResize() {
    super.viewWillStartLiveResize()
    holdReports(.resizing)
  }

  override func viewDidEndLiveResize() {
    super.viewDidEndLiveResize()
    releaseReports(.resizing)
  }

  /// Holds the viewport while the picture's room is on its way to another size, as the window enters or leaves full
  /// screen, so the other Mac is told only the size it goes to.
  ///
  /// - Parameter reason: Why it waits, let go on its own.
  func holdReports(_ reason: ViewportHold) {
    report.hold(reason)
  }

  /// Lets the viewport go for `reason`, telling the size the picture went to if it changed and nothing else holds it.
  ///
  /// - Parameter reason: Why it waited.
  func releaseReports(_ reason: ViewportHold) {
    report.release(reason)
    reportViewport()
  }

  /// Tells the other Mac the viewport the picture has at Fit in `room`, which the window is on its way to, so its
  /// picture starts once, at its final size.
  ///
  /// - Parameter room: The picture's room once the window gets there, in points.
  func tellAhead(room: CGSize) {
    // At 100% the viewport is the display's own pixels whatever the room.
    guard let display, scale == .fit else {
      return
    }
    let points = PictureFit.frame(display: picture.shape, in: room).size
    let pixels = convertToBacking(NSRect(origin: .zero, size: points)).size
    let viewport = Viewport(display: display.id, width: UInt32(pixels.width), height: UInt32(pixels.height))
    if let told = report.ahead(viewport) {
      events.resized(told)
    }
  }

  // At 100% the picture is sized again when the new screen's scale differs, keeping the middle of what shows: the
  // picture's origin is at its bottom, so an edge would drift.
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    if scale == .actual, let size = actualSize, size != picture.frame.size {
      let shown = scroller.contentView.bounds
      let before = picture.frame.size
      let middle = CGPoint(x: shown.midX / max(before.width, 1), y: shown.midY / max(before.height, 1))
      picture.frame = NSRect(origin: .zero, size: size)
      picture.scroll(NSPoint(x: middle.x * size.width - shown.width / 2, y: middle.y * size.height - shown.height / 2))
    }
    reportViewport()
  }

  private func showOverlay(_ view: ViewerOverlay) {
    if let overlay {
      overlay.rootView = view
      return
    }
    let made = PassThroughHostingView(rootView: view)
    made.sizingOptions = []
    made.safeAreaRegions = []
    addSubview(made, positioned: .below, relativeTo: card)
    overlay = made
    needsLayout = true
  }

  private func relayOut() {
    needsLayout = true
    layoutSubtreeIfNeeded()
    reportViewport()
  }

  // The picture's size at 100%: one of the other Mac's pixels per pixel here.
  private var actualSize: NSSize? {
    guard let display else {
      return nil
    }
    return convertFromBacking(NSSize(width: Int(display.pixelWidth), height: Int(display.pixelHeight)))
  }

  private func sizeActual() {
    guard let size = actualSize else {
      return
    }
    picture.frame = NSRect(origin: .zero, size: size)
    picture.scroll(NSPoint(x: 0, y: max(0, size.height - scroller.contentSize.height)))
  }

  // The picture's corner: rounded on the card, square while the stage takes the screen.
  private var corner: CGFloat {
    takesScreen ? .zero : MainLayout.screenRadius
  }

  // At Fit the picture is rounded itself, on the card's ground; at 100% the scroll view it moves in is, on black. While
  // the stage takes the screen, both stand on black.
  private func roundCorners() {
    let fits = scale == .fit
    picture.metalLayer.cornerRadius = fits ? corner : .zero
    picture.metalLayer.masksToBounds = fits
    scroller.layer?.cornerRadius = fits ? .zero : corner
    scroller.layer?.masksToBounds = !fits
    scroller.drawsBackground = takesScreen || !fits
    scroller.backgroundColor = .black
  }

  // The card's corner of the picture, at every layout: a transfer coming or changing lays the pane out again.
  private func placeCard(in area: NSRect) {
    card.place(in: area)
    cardMoved()
  }

  // Tells the other Mac the picture's viewport, if it is to be told now.
  private func reportViewport() {
    guard let display else {
      return
    }
    let pixels = picture.pixels
    let viewport = Viewport(display: display.id, width: UInt32(pixels.width), height: UInt32(pixels.height))
    if let told = report.next(viewport) {
      events.resized(told)
    }
  }

  private func showControlNote() {
    noteTimer?.cancel()
    noteShown = true
    // Once a visit: after that, the ring alone says control is on.
    noteSeen = true
    // Unstructured: the note holds a moment, then fades; a new note or the visit ending cancels it.
    noteTimer = Task { [weak self] in
      guard (try? await Task.sleep(for: Motion.noteHold)) != nil, let self, let chrome = self.chrome else {
        return
      }
      self.noteShown = false
      self.apply(chrome)
    }
  }
}
