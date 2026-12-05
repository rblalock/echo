import AppKit
import EchoUI

/// The window's way into full screen and out of it, as macOS announces it (``FullScreenState``): the picture covered
/// meanwhile and its size told the other Mac once each way, before the window moves. The window holds the picture's
/// size until it lands. In full screen, the screen's edges follow control (``ScreenEdges``).
extension MainController {
  /// The window sets off into full screen.
  ///
  /// - Parameters:
  ///   - frame: The frame it rests at as it sets off.
  ///   - visible: The visible frame of its screen.
  ///   - screen: Its screen's number.
  func enterFullScreen(from frame: CGRect, within visible: CGRect?, screen: UInt32?) {
    var next = session
    let room = next.fullScreen.enter(from: frame, within: visible, screen: screen, barStays: barStays)
    session = next
    if let room {
      pane.tellAhead(room: room)
    }
  }

  /// The window sets off out of full screen, its content going from one size to another in one motion.
  ///
  /// - Parameters:
  ///   - content: The content's size as it sets off.
  ///   - target: The content's size in the frame it goes to.
  func leaveFullScreen(from content: CGSize, to target: CGSize) {
    giveEdgesBack()
    var next = session
    let room = next.fullScreen.leave(from: content, to: target)
    session = next
    pane.tellAhead(room: room)
  }

  /// The window sets off to a frame for its picture's shape: the picture's size there goes the other Mac now.
  ///
  /// - Parameter content: The content's size in that frame.
  func tellPictureAhead(content: CGSize) {
    pane.tellAhead(room: MainLayout.pictureRoom(window: content, isFullScreen: false, band: .zero, chromeShare: 1))
  }

  /// macOS proposes the options for full screen as the window sets off into it: the watching ones go back, as the
  /// picture is covered until the window lands.
  ///
  /// - Parameter proposed: What macOS proposed, which carries the person's own menu bar setting.
  /// - Returns: The options to use.
  func proposeScreenOptions(_ proposed: NSApplication.PresentationOptions) -> NSApplication.PresentationOptions {
    proposedScreenOptions = proposed
    return ScreenEdges.options(proposed: proposed, controlling: false)
  }

  /// macOS proposes the window's size in full screen.
  ///
  /// - Parameter size: The size proposed.
  func proposeScreenSize(_ size: CGSize) {
    if let room = session.fullScreen.propose(size, barStays: barStays) {
      pane.tellAhead(room: room)
    }
  }

  /// The window has landed, in full screen or not, or closed: the picture is uncovered once nothing else covers it.
  ///
  /// - Parameters:
  ///   - isFullScreen: Whether the window is in full screen now.
  ///   - band: The height a title bar that stays covers in full screen, else 0.
  func endScreenChange(isFullScreen: Bool, band: CGFloat) {
    var next = session
    next.fullScreen.land(isFullScreen: isFullScreen, band: band)
    replayHintIfDue(&next)
    session = next
  }

  /// The window's layout rect changed: a title bar that stays covers this band.
  ///
  /// - Parameter band: Its height, or 0.
  func measureFullScreenBand(_ band: CGFloat) {
    var screen = session.fullScreen
    screen.measure(band: band)
    if screen != session.fullScreen {
      session.fullScreen = screen
    }
  }

  /// The title bar in full screen took its height, which the sidebar over the picture keeps clear of.
  ///
  /// - Parameter height: Its height.
  func measureFullScreenBar(_ height: CGFloat) {
    var screen = session.fullScreen
    screen.measure(barHeight: height)
    if screen != session.fullScreen {
      session.fullScreen = screen
    }
  }

  /// The screen's edges are this Mac's again, as the window leaves full screen or closes in it, so no controlling set
  /// outlives it.
  func giveEdgesBack() {
    if session.fullScreen.isFullScreen {
      assignEdges(controlling: false)
    }
  }

  // Whether the title bar will stay in full screen: the options macOS proposed don't hide the menu bar.
  private var barStays: Bool {
    !proposedScreenOptions.contains(.autoHideMenuBar)
  }

  /// Gives this Mac's menu bar to the other Mac's while the person controls it, and gives it back as control stops,
  /// again whenever macOS has put its own set back. Assigned only to a window landed in full screen on the Space on
  /// screen, as the set is for full screen alone and off its Space macOS takes it back anyway. Assigning while Echo
  /// isn't the active app raises nothing, so a settle then is safe.
  ///
  /// - Parameters:
  ///   - isFullScreen: Whether the window is in full screen, as its style says.
  ///   - isOnActiveSpace: Whether the window's Space is the one on screen.
  func settleEdges(isFullScreen: Bool, isOnActiveSpace: Bool) {
    guard isFullScreen, isOnActiveSpace, session.fullScreen.isFullScreen, session.fullScreen.hasLanded else {
      return
    }
    assignEdges(controlling: pane.isControlling)
  }

  private func assignEdges(controlling: Bool) {
    let app = NSApplication.shared
    let proposed = proposedScreenOptions
    if let change = ScreenEdges.change(from: app.presentationOptions, proposed: proposed, controlling: controlling) {
      app.presentationOptions = change
    }
  }
}
