import AppKit
import EchoHost
import EchoUI
import EchoViewer
import EchoWire
import SwiftUI

/// The window that shows the other Mac: a toolbar band, then the picture in the other Mac's shape, as large as
/// the screen allows up to one point per point. Over the picture sit only the solid overlays; while there is no
/// picture, a message fills its place. Input goes to the other Mac only while controlling and the window is key, with
/// this Mac at its screen: not locked, asleep or switched to another user.
final class ViewerWindow: NSObject, NSWindowDelegate {
  private static let startingSize = NSSize(width: 960, height: 600)
  private static let smallest: CGFloat = 480
  private static let toolbarName = "viewer"

  private let window: NSWindow
  private let picture = PictureView()
  private let scroller = NSScrollView()
  // In full screen the toolbar rides in the title bar, which macOS slides down with the menu bar at the top edge.
  private let fullScreenBar = NSTitlebarAccessoryViewController()
  private var windowed: [NSLayoutConstraint] = []
  private var full: [NSLayoutConstraint] = []
  private var leading: Double = 0
  // Whether the picture is in the window, not full screen: set as the layout changes, before macOS says so.
  private var inWindow = true
  // The other display changed shape while in full screen: the window takes the new shape on the way out.
  private var reshapedInFullScreen = false
  // Whether the live resize under way is a corner's.
  private var cornerResize = false
  // The window's frame at Fit when the person went to 100%, which Fit gives back; let go when the display's shape
  // changes, as that frame no longer has it.
  private var fitFrame: NSRect?
  // What was drawn last, so an update that changes nothing draws nothing.
  private var drawn: (chrome: ViewerChromeState, leading: Double, pulse: Int, note: Bool)?
  private var noteSeen = false
  private let toolbar: NSHostingView<ViewerToolbar>
  private let overlay: PassThroughHostingView<ViewerOverlay>
  // The transfer card in the picture's bottom-right corner, taking clicks, for its Cancel.
  private let chip: NSHostingView<TransferChip>
  private var chipShown = false
  // How the transfer the chip shows stood when last drawn, so its ending cross-fades in.
  private var chipMark: TransferState.Mark?
  private let stage: NSHostingView<ViewerMessageView>
  private let input: ViewerInput
  private let preferences: Preferences
  private let onResize: (Viewport) -> Void
  private let onVisible: (Bool) -> Void
  private let onFullScreen: (Bool) -> Void
  private let hidden: HiddenWindows
  private let onEvent: (ViewerEvent) -> Void
  private let onClose: () -> Void
  private var chrome: ViewerChromeState
  private var display: DisplayInfo?
  private var reported: Viewport?
  // Whether the picture was asked for while a fit was under way, so it is asked for once the fit ends.
  private var askAfterFit = false
  // While the window animates to the other display's shape: the target was reported, the steps are not. Counted, as a
  // second fit can start while the first still animates, and the first's end must not let the second's steps out.
  private var fits = 0
  private var fitting: Bool {
    fits > 0
  }
  // Whether the stage is showing a message, or on its way to: what a fade aims at, not where it is.
  private var stageShown = true
  private var keyUps: Any?
  private var pulse = 0
  private var noteShown = false
  private var noteTimer: Task<Void, Never>?
  private var controlling = false
  // This Mac locked, asleep or switched to another user counts as the window not being key.
  private lazy var away = AwayWatch { [weak self] in
    self?.route()
  }
  private lazy var keys = KeyCapture { [input] key, isPaste in
    if isPaste {
      input.paste(key)
    } else {
      input.input(.key(key))
    }
  } onToggle: { [weak self] in
    self?.onEvent(.toggleControl)
  }

  /// Creates the window, not yet shown.
  ///
  /// - Parameters:
  ///   - chrome: What it first draws.
  ///   - input: Where the person's input goes, with a let go whenever control stops.
  ///   - preferences: Whether system shortcuts go to the other Mac.
  ///   - hidden: Where the window is left out of the picture this Mac shares, while it is open.
  ///   - onResize: Called with the picture's viewport whenever its pixels change.
  ///   - onVisible: Called when the window can be seen, or no longer: minimised, or wholly covered.
  ///   - onFullScreen: Called as the window enters full screen, or leaves it.
  ///   - onEvent: Called with what the person does in the toolbar and messages.
  ///   - onDragging: Called as files are dragged over the picture, with whether they are over it; whether they'd go.
  ///   - onDragEnded: Called when the drag leaves or ends.
  ///   - onDrop: Called with what was let go on the picture, and where.
  ///   - onClose: Called when the person closes the window.
  init(
    chrome: ViewerChromeState,
    input: ViewerInput,
    preferences: Preferences,
    hidden: HiddenWindows,
    onResize: @escaping (Viewport) -> Void,
    onVisible: @escaping (Bool) -> Void,
    onFullScreen: @escaping (Bool) -> Void,
    onEvent: @escaping (ViewerEvent) -> Void,
    onDragging: @escaping (Bool) -> Bool,
    onDragEnded: @escaping () -> Void,
    onDrop: @escaping (NSPasteboard, UInt16, UInt16) -> Void,
    onClose: @escaping () -> Void
  ) {
    self.chrome = chrome
    self.input = input
    self.preferences = preferences
    self.hidden = hidden
    self.onResize = onResize
    self.onVisible = onVisible
    self.onFullScreen = onFullScreen
    self.onEvent = onEvent
    self.onClose = onClose
    toolbar = NSHostingView(rootView: ViewerToolbar(state: chrome, leading: leading, pulse: 0) { _ in })
    overlay = PassThroughHostingView(rootView: ViewerOverlay(state: chrome, showsControlNote: false, inWindow: true))
    chip = NSHostingView(rootView: TransferChip(state: TransferState(line: "", mark: .going)) { _ in })
    stage = NSHostingView(
      rootView: ViewerMessageView(message: .blank) { _ in }
    )
    window = NSWindow(
      contentRect: NSRect(origin: .zero, size: Self.startingSize),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )
    super.init()
    // The window sizes itself from the other Mac's display; the SwiftUI parts only fill what they are given.
    toolbar.sizingOptions = []
    overlay.sizingOptions = []
    stage.sizingOptions = []
    // The toolbar is the title bar, with the window's buttons in it: no safe area pushes it down.
    toolbar.safeAreaRegions = []
    overlay.safeAreaRegions = []
    stage.safeAreaRegions = []
    chip.safeAreaRegions = []
    chip.sizingOptions = [.intrinsicContentSize]
    chip.isHidden = true
    window.title = chrome.name
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    // An empty unified toolbar makes the title bar the toolbar band's height, so the window's buttons sit centred in
    // it, as in any macOS window with a toolbar.
    window.toolbar = NSToolbar(identifier: Self.toolbarName)
    window.toolbarStyle = .unified
    leading = Self.afterButtons(window)
    window.isReleasedWhenClosed = false
    window.collectionBehavior.insert(.fullScreenPrimary)
    window.contentMinSize = NSSize(width: Self.smallest, height: Self.smallest / 2)
    window.delegate = self
    window.contentView = layout()
    picture.input = input
    picture.onWatchingInput = { [weak self] in self?.pulseControl() }
    picture.onDragging = onDragging
    picture.onDragEnded = onDragEnded
    picture.onDrop = onDrop
    window.center()
    picture.frame = NSRect(origin: .zero, size: scroller.contentSize)
    apply(chrome)
  }

  // The picture is the scroll view's document: it fills the view to fit, and is the other Mac's size at 100%. What
  // sits over it (the overlay, a message) covers only the visible part. In full screen the picture fills the screen
  // and the toolbar moves to the title bar.
  private func layout() -> NSView {
    let content = NSView()
    scroller.contentView = CenteringClipView()
    scroller.documentView = picture
    scroller.drawsBackground = true
    scroller.backgroundColor = .black
    scroller.hasHorizontalScroller = true
    scroller.hasVerticalScroller = true
    scroller.autohidesScrollers = true
    picture.autoresizingMask = [.width, .height]
    for view in [scroller, stage, overlay, chip, toolbar] as [NSView] {
      view.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(view)
    }
    let area = [stage, overlay].flatMap { view in
      [
        view.topAnchor.constraint(equalTo: scroller.topAnchor),
        view.leadingAnchor.constraint(equalTo: scroller.leadingAnchor),
        view.trailingAnchor.constraint(equalTo: scroller.trailingAnchor),
        view.bottomAnchor.constraint(equalTo: scroller.bottomAnchor),
      ]
    }
    NSLayoutConstraint.activate(
      area + [
        chip.trailingAnchor.constraint(equalTo: scroller.trailingAnchor, constant: -ViewerLayout.transferBottom),
        chip.bottomAnchor.constraint(equalTo: scroller.bottomAnchor, constant: -ViewerLayout.transferBottom),
        chip.widthAnchor.constraint(
          lessThanOrEqualTo: scroller.widthAnchor,
          constant: -ViewerLayout.transferBottom * 2
        ),
        scroller.leadingAnchor.constraint(equalTo: content.leadingAnchor),
        scroller.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        scroller.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      ]
    )
    full = [scroller.topAnchor.constraint(equalTo: content.topAnchor)]
    windowed = Self.pin(toolbar, in: content) + [scroller.topAnchor.constraint(equalTo: toolbar.bottomAnchor)]
    NSLayoutConstraint.activate(windowed)
    fullScreenBar.layoutAttribute = .bottom
    // Hidden with the menu bar, and shown with it when the pointer reaches the top.
    fullScreenBar.fullScreenMinHeight = 0
    return content
  }

  // The toolbar across the window's top, the window's buttons in it.
  private static func pin(_ toolbar: NSView, in content: NSView) -> [NSLayoutConstraint] {
    [
      toolbar.topAnchor.constraint(equalTo: content.topAnchor),
      toolbar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      toolbar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      toolbar.heightAnchor.constraint(equalToConstant: ViewerLayout.toolbar),
    ]
  }

  /// Fit, or one of the other Mac's pixels per pixel here, with the picture scrolling.
  ///
  /// - Parameter scale: The scale.
  func show(scale: ViewerScale) {
    guard let display else {
      return
    }
    switch scale {
    case .fit:
      picture.autoresizingMask = [.width, .height]
      picture.frame = NSRect(origin: .zero, size: scroller.contentSize)
      window.contentMaxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
      if !window.styleMask.contains(.fullScreen) {
        fit(display)
      }
    case .actual:
      // Never mid-fit, when the frame is on its way to another size.
      if !picture.isScrolling, !fitting, !window.styleMask.contains(.fullScreen) {
        fitFrame = window.frame
      }
      sizeActual(display)
    }
    picture.isScrolling = scale == .actual
    // Sent only if the size changed: the same size again would restart the picture for nothing.
    if !fitting {
      report()
    }
  }

  // At 100%: one of the other Mac's pixels per pixel here, opening at its top left, where its menu bar is.
  private func sizeActual(_ display: DisplayInfo) {
    let backing = window.backingScaleFactor
    let size = NSSize(width: CGFloat(display.pixelWidth) / backing, height: CGFloat(display.pixelHeight) / backing)
    picture.autoresizingMask = []
    picture.frame = NSRect(origin: .zero, size: size)
    window.contentMaxSize = NSSize(width: size.width, height: size.height + ViewerLayout.toolbar)
    picture.scroll(NSPoint(x: 0, y: max(0, size.height - scroller.contentSize.height)))
  }

  /// A new session knows no size yet: the next report sends the size, whatever it is.
  func newSession() {
    reported = nil
  }

  /// Asks the other Mac for the picture again at the size it shows now, which starts it afresh there.
  func askForPicture() {
    // During a fit, asked once it ends, at the size it went to.
    guard !fitting else {
      askAfterFit = true
      return
    }
    reported = nil
    report()
  }

  /// Enters or leaves full screen.
  func toggleFullScreen() {
    window.toggleFullScreen(nil)
  }

  // In full screen the picture takes the whole screen and the toolbar moves into the title bar, which macOS slides
  // down with the menu bar when the pointer reaches the top, notch or not, and hides with it. The window's own
  // toolbar, which only sizes the title bar in a window, goes: macOS would keep it on screen as an empty band.
  func windowWillEnterFullScreen(_ notification: Notification) {
    enterFullScreenLayout()
  }

  // Leaving didn't happen after all: the window is laid out for full screen again.
  func windowDidFailToExitFullScreen(_ window: NSWindow) {
    enterFullScreenLayout()
  }

  private func enterFullScreenLayout() {
    window.toolbar = nil
    NSLayoutConstraint.deactivate(windowed)
    toolbar.removeFromSuperview()
    toolbar.translatesAutoresizingMaskIntoConstraints = true
    toolbar.frame = NSRect(x: 0, y: 0, width: window.frame.width, height: ViewerLayout.toolbar)
    fullScreenBar.view = toolbar
    window.addTitlebarAccessoryViewController(fullScreenBar)
    NSLayoutConstraint.activate(full)
    leading = ViewerLayout.fullScreenInset
    inWindow = false
    onFullScreen(true)
    // An opaque title bar, so the toolbar reads on its own background when macOS shows it over the picture.
    window.titlebarAppearsTransparent = false
  }

  func windowWillExitFullScreen(_ notification: Notification) {
    leaveFullScreenLayout()
  }

  // Entering didn't happen after all: the window is laid out as a window again.
  func windowDidFailToEnterFullScreen(_ window: NSWindow) {
    leaveFullScreenLayout()
  }

  private func leaveFullScreenLayout() {
    if let index = window.titlebarAccessoryViewControllers.firstIndex(of: fullScreenBar) {
      window.removeTitlebarAccessoryViewController(at: index)
    }
    fullScreenBar.view = NSView()
    toolbar.removeFromSuperview()
    toolbar.translatesAutoresizingMaskIntoConstraints = false
    window.contentView?.addSubview(toolbar)
    NSLayoutConstraint.deactivate(full)
    if let content = window.contentView {
      windowed = Self.pin(toolbar, in: content) + [scroller.topAnchor.constraint(equalTo: toolbar.bottomAnchor)]
      NSLayoutConstraint.activate(windowed)
    }
    window.toolbar = NSToolbar(identifier: Self.toolbarName)
    window.toolbarStyle = .unified
    window.titlebarAppearsTransparent = true
    leading = Self.afterButtons(window)
    inWindow = true
    onFullScreen(false)
  }

  // Leaving full screen, AppKit gives back the frame from before it. That frame is refitted when the display changed
  // shape, or when it was 100%'s and Fit was chosen meanwhile.
  func windowDidExitFullScreen(_ notification: Notification) {
    if reshapedInFullScreen || fitFrame != nil, let display, !picture.isScrolling {
      fit(display)
    }
    reshapedInFullScreen = false
  }

  // After the window's buttons, measured, as their size differs between macOS versions.
  private static func afterButtons(_ window: NSWindow) -> Double {
    let buttons = window.standardWindowButton(.zoomButton)?.frame.maxX ?? 0
    return buttons + ViewerLayout.afterWindowButtons
  }

  /// The layer the picture is drawn into.
  var layer: CAMetalLayer {
    picture.metalLayer
  }

  /// Draws the chrome, and routes input for its mode.
  ///
  /// - Parameter chrome: What to draw.
  func apply(_ chrome: ViewerChromeState) {
    let wasControlling = self.chrome.mode == .controlling && self.chrome.hasPicture
    self.chrome = chrome
    let nowControlling = chrome.mode == .controlling && chrome.hasPicture
    if nowControlling, !wasControlling, !noteSeen {
      showControlNote()
    }
    route()
    let note = noteShown && nowControlling
    if let drawn, drawn.chrome == chrome, drawn.leading == leading, drawn.pulse == pulse,
      drawn.note == note
    {
      return
    }
    drawn = (chrome, leading, pulse, note)
    window.title = chrome.name
    toolbar.rootView = ViewerToolbar(state: chrome, leading: leading, pulse: pulse) {
      [weak self] in self?.onEvent($0)
    }
    showStage(chrome.message)
    showChip(chrome.transfer)
    overlay.rootView = ViewerOverlay(
      state: chrome,
      showsControlNote: note,
      inWindow: inWindow
    )
  }

  // A message cross-fades with the picture: one going keeps its words while it fades, and once hidden the stage holds
  // a blank, so nothing animates unseen. A message that comes back mid-fade turns the fade around.
  private func showStage(_ message: ViewerMessage?) {
    if let message {
      stage.rootView = ViewerMessageView(message: message) { [weak self] in self?.onEvent($0) }
    }
    let shown = message != nil
    guard shown != stageShown else {
      return
    }
    stageShown = shown
    if shown, stage.isHidden {
      stage.alphaValue = 0
      stage.isHidden = false
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.crossFade
      context.timingFunction = .strong
      stage.animator().alphaValue = shown ? 1 : 0
    } completionHandler: {
      MainActor.assumeIsolated {
        guard !self.stageShown else {
          return
        }
        self.stage.isHidden = true
        self.stage.rootView = ViewerMessageView(message: .blank) { _ in }
      }
    }
  }

  // The chip fades in and out as the stage does; while it shows it follows the transfer, and how it ended cross-fades
  // in over how far it had got.
  private func showChip(_ transfer: TransferState?) {
    if let transfer {
      if chipShown, let chipMark, chipMark != transfer.mark {
        chip.crossFadeNextChange(over: Motion.crossFade)
      }
      chipMark = transfer.mark
      chip.rootView = TransferChip(state: transfer) { [weak self] in self?.onEvent($0) }
    }
    let shown = transfer != nil
    guard shown != chipShown else {
      return
    }
    chipShown = shown
    if shown {
      chip.alphaValue = 0
      chip.isHidden = false
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.crossFade
      context.timingFunction = .strong
      chip.animator().alphaValue = shown ? 1 : 0
    } completionHandler: {
      MainActor.assumeIsolated {
        if !self.chipShown {
          self.chip.isHidden = true
        }
      }
    }
  }

  /// Fits the window to the other Mac's display when its shape changes, and reports the viewport if it changed: the
  /// same display again sends nothing, so the picture isn't started twice. A new connection asks with
  /// ``askForPicture()``.
  ///
  /// - Parameter display: The display shown.
  func show(display: DisplayInfo) {
    let reshaped = self.display?.pixelWidth != display.pixelWidth || self.display?.pixelHeight != display.pixelHeight
    self.display = display
    picture.shape = CGSize(width: Int(display.pixelWidth), height: Int(display.pixelHeight))
    if reshaped {
      fitFrame = nil
      // The least size has the display's shape, so an edge dragged to it is never pushed taller by AppKit.
      // The content runs under the title bar, so its least size is the window's.
      if let least = shape?.least {
        window.contentMinSize = least
      }
    }
    if reshaped, picture.isScrolling {
      // At 100% the picture takes the new display's size before the one report, so the stream starts once.
      sizeActual(display)
    } else if reshaped, !window.styleMask.contains(.fullScreen) {
      fit(display)
    } else if reshaped {
      reshapedInFullScreen = true
    }
    // A fit already asked for its size.
    if !fitting {
      report()
    }
  }

  // The window goes back to where Fit had it before 100%, or else takes the other display's shape, as large as fits
  // its screen, around where it is now and kept on that screen: a window the person moved stays where they put it.
  // The other Mac is asked for the picture at its final size at once, and the window moves there without holding
  // anything up.
  private func fit(_ display: DisplayInfo) {
    // The kept frame is given back once: Fit again afterwards fits the screen.
    let frame = keptFrame() ?? fitted(display)
    fitFrame = nil
    let content = window.contentRect(forFrameRect: frame).size
    report(NSSize(width: content.width, height: content.height - ViewerLayout.toolbar))
    fits += 1
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.windowFit
      context.timingFunction = .strong
      let animator = window.animator()
      animator.setFrame(frame, display: true)
    } completionHandler: {
      MainActor.assumeIsolated {
        self.fits -= 1
        guard !self.fitting else {
          return
        }
        if self.askAfterFit {
          self.askAfterFit = false
          self.reported = nil
        }
        self.report()
      }
    }
  }

  // Fit as the person left it before 100%, while it lies whole on the screen the window is on now: a window moved to
  // another screen at 100% fits there, and the picture is asked for once, at that screen's scale.
  private func keptFrame() -> NSRect? {
    guard let kept = fitFrame, window.screen?.visibleFrame.contains(kept) == true else {
      return nil
    }
    return kept
  }

  // The display's shape, as large as fits the window's screen, around the window's middle.
  private func fitted(_ display: DisplayInfo) -> NSRect {
    let visible = window.screen?.visibleFrame ?? window.frame
    let size = Self.size(for: display, within: visible.size)
    let content = NSSize(width: size.width, height: size.height + ViewerLayout.toolbar)
    let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: content))
    let x = min(max(window.frame.midX - frame.width / 2, visible.minX), visible.maxX - frame.width)
    let y = min(max(window.frame.midY - frame.height / 2, visible.minY), visible.maxY - frame.height)
    return NSRect(origin: NSPoint(x: x, y: y), size: frame.size)
  }

  /// Shows the window in front. While it is open, Echo is in the Dock and the app switcher.
  func show() {
    // Another Mac's screen never goes on to a Mac watching this one: left out before it is first on screen, as the
    // window was made with its number.
    hidden.hide(window.windowNumber)
    away.start()
    NSApplication.shared.setActivationPolicy(.regular)
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  /// Closes the window without telling `onClose`.
  func dismiss() {
    stopInput()
    keys.stop()
    away.stop()
    noteTimer?.cancel()
    window.delegate = nil
    window.close()
    // Only once it is off screen, so no last frame of it goes out.
    hidden.unhide(window.windowNumber)
    NSApplication.shared.setActivationPolicy(.accessory)
  }

  // Input goes to the other Mac only while controlling with the window key: keys through the tap when system
  // shortcuts are on, and the key ups AppKit holds back while ⌘ is down. The modifier keys held as it starts go
  // first, as the other Mac never saw them go down. Anything held is let go when it ends.
  private func route() {
    let wanted = InputRoute.isControlling(isKey: isKey, chrome)
    defer { catchKeys() }
    guard wanted != controlling else {
      return
    }
    controlling = wanted
    if wanted {
      window.makeFirstResponder(picture)
      picture.isTakingInput = true
      input.arrive()
      let flags = CGEventSource.flagsState(.combinedSessionState)
      for key in InputMapping.held(NSEvent.ModifierFlags(rawValue: UInt(flags.rawValue))) {
        input.input(.key(key))
      }
      keyUps = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
        guard let self, event.window === self.window, event.modifierFlags.contains(.command) else {
          return event
        }
        self.picture.keyUpWithCommand(event)
        return nil
      }
    } else {
      stopInput()
      input.input(.letGo(LetGo()))
    }
  }

  // Changing what the tap catches keeps the tap; it goes only when nothing is caught, or the window goes.
  private func catchKeys() {
    switch InputRoute.caught(isKey: isKey, chrome, systemShortcuts: preferences.systemShortcuts) {
    case .everything:
      keys.start(everything: true)
    case .toggle:
      keys.start(everything: false)
    case .nothing:
      keys.stop()
    }
  }

  // Key, with this Mac at its screen.
  private var isKey: Bool {
    window.isKeyWindow && !away.isAway
  }

  private func stopInput() {
    picture.isTakingInput = false
    if let keyUps {
      NSEvent.removeMonitor(keyUps)
    }
    keyUps = nil
  }

  private func showControlNote() {
    noteTimer?.cancel()
    noteShown = true
    // Once a window: after that, the ring alone says control is on.
    noteSeen = true
    // Unstructured: the note holds a moment, then fades; a new note or the window closing cancels it.
    noteTimer = Task { [weak self] in
      guard (try? await Task.sleep(for: Motion.noteHold)) != nil, let self else {
        return
      }
      self.noteShown = false
      self.apply(self.chrome)
    }
  }

  // A click on the picture while watching sends nothing; Control pulses once instead.
  private func pulseControl() {
    pulse += 1
    apply(chrome)
  }

  func windowDidChangeOcclusionState(_ notification: Notification) {
    onVisible(window.occlusionState.contains(.visible))
  }

  func windowDidResize(_ notification: Notification) {
    if !picture.isScrolling {
      picture.frame = NSRect(origin: .zero, size: scroller.contentSize)
    }
    if !window.inLiveResize, !fitting {
      report()
    }
  }

  func windowDidEndLiveResize(_ notification: Notification) {
    cornerResize = false
    report()
  }

  // At 100% the picture is sized again only when the new screen's scale differs, and keeps the part the person was
  // looking at; on a screen of the same scale nothing moves.
  func windowDidChangeBackingProperties(_ notification: Notification) {
    let old = notification.userInfo?[NSWindow.oldScaleFactorUserInfoKey] as? CGFloat
    if picture.isScrolling, let old, old != window.backingScaleFactor {
      // The middle of what shows is kept: the picture's origin is at its bottom, so an edge would drift.
      let shown = scroller.contentView.bounds
      let before = picture.frame.size
      let middle = CGPoint(x: shown.midX / max(before.width, 1), y: shown.midY / max(before.height, 1))
      show(scale: .actual)
      let after = picture.frame.size
      picture.scroll(
        NSPoint(x: middle.x * after.width - shown.width / 2, y: middle.y * after.height - shown.height / 2)
      )
    }
    report()
  }

  // Resizing keeps the picture in the other Mac's shape under the toolbar, so Fit never letterboxes: an edge keeps
  // the length it was dragged to, and a corner takes the shaped size nearest the pointer.
  func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
    guard !picture.isScrolling else {
      return frameSize
    }
    // Once a step changes both lengths, a corner is being dragged until the resize ends.
    let size = sender.frame.size
    if sender.inLiveResize, WindowShape.dragsCorner(frameSize, from: size) {
      cornerResize = true
    }
    return shaped(frameSize, from: size, corner: cornerResize && sender.inLiveResize)
  }

  func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame newFrame: NSRect) -> NSRect {
    let size = shaped(newFrame.size, from: .zero)
    let fitted = size.height > newFrame.height ? shaped(NSSize(width: 0, height: newFrame.height), from: .zero) : size
    return NSRect(origin: NSPoint(x: newFrame.minX, y: newFrame.maxY - fitted.height), size: fitted)
  }

  private func shaped(_ proposed: NSSize, from current: NSSize, corner: Bool = false) -> NSSize {
    shape?.size(for: proposed, from: current, corner: corner) ?? proposed
  }

  // The display's shape under the toolbar; nil before a display is known.
  private var shape: WindowShape? {
    guard let display, display.pixelWidth > 0, display.pixelHeight > 0 else {
      return nil
    }
    let ratio = CGFloat(display.pixelHeight) / CGFloat(display.pixelWidth)
    return WindowShape(ratio: ratio, toolbar: ViewerLayout.toolbar, smallest: Self.smallest)
  }

  func windowDidResignKey(_ notification: Notification) {
    route()
  }

  func windowDidBecomeKey(_ notification: Notification) {
    route()
  }

  func windowWillClose(_ notification: Notification) {
    // Taken off screen before it stops being left out, so no last frame of it goes out.
    window.orderOut(nil)
    hidden.unhide(window.windowNumber)
    stopInput()
    keys.stop()
    away.stop()
    noteTimer?.cancel()
    input.input(.letGo(LetGo()))
    window.delegate = nil
    NSApplication.shared.setActivationPolicy(.accessory)
    onClose()
  }

  // The viewport for the picture at `points`, or as it is now.
  private func report(_ points: NSSize? = nil) {
    guard let display, points != nil || !fitting else {
      return
    }
    let pixels = points.map { picture.convertToBacking(NSRect(origin: .zero, size: $0)).size } ?? picture.pixels
    let viewport = Viewport(display: display.id, width: UInt32(pixels.width), height: UInt32(pixels.height))
    guard viewport != reported, viewport.width > 0, viewport.height > 0 else {
      return
    }
    reported = viewport
    onResize(viewport)
  }

  private static func size(for display: DisplayInfo, within screen: NSSize) -> NSSize {
    let points = NSSize(width: Int(display.pointWidth), height: Int(display.pointHeight))
    guard points.width > 0, points.height > 0 else {
      return points
    }
    let scale = min(1, screen.width / points.width, (screen.height - ViewerLayout.toolbar) / points.height)
    let width = points.width * scale
    let height = points.height * scale
    return NSSize(width: width.rounded(), height: height.rounded())
  }
}
