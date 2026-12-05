import AppKit
import SwiftUI

/// Full screen, relayed to the controller in the turns macOS announces it. The way in is macOS's own; the way out is
/// Echo's, the window going straight to the frame it ends at (``WindowFrames``), as macOS's would land it on the frame
/// the person last gave it and a second move would follow. The layout the window lands in is drawn in the same turn as
/// will-enter and will-exit and at each size on the way, so nothing half way is ever drawn; on the way out the
/// window's chrome grows in with the move (``FullScreenState/chromeShare(window:)``). A call that ends a change reads
/// the window's style for where it is, as a failed exit can be followed by a real one, already out of full screen.
/// The screen's edges are settled whenever control changes, the window lands or becomes key, and whenever it hears its
/// screen change: macOS puts its own options back as the window lands and as it comes back to its Space, and the
/// window hears that as a change of screen, after the options have changed.
extension MainWindow {
  func window(
    _ window: NSWindow,
    willUseFullScreenPresentationOptions proposedOptions: NSApplication.PresentationOptions
  ) -> NSApplication.PresentationOptions {
    controller.proposeScreenOptions(proposedOptions)
  }

  func window(_ window: NSWindow, willUseFullScreenContentSize proposedSize: NSSize) -> NSSize {
    controller.proposeScreenSize(proposedSize)
    return proposedSize
  }

  func windowWillEnterFullScreen(_ notification: Notification) {
    pane.holdReports(.fullScreen)
    controller.enterFullScreen(from: frames.resting(frame), within: screen?.visibleFrame, screen: screenNumber)
    settle()
  }

  func windowDidEnterFullScreen(_ notification: Notification) {
    landed()
  }

  func windowDidFailToEnterFullScreen(_ window: NSWindow) {
    landed()
  }

  func windowWillExitFullScreen(_ notification: Notification) {
    _ = beginExit()
  }

  // The way out is the window's own, so it lands where it ends, in one motion.
  func customWindowsToExitFullScreen(for window: NSWindow) -> [NSWindow]? {
    [self]
  }

  // Out of full screen from its first frame, as macOS asks of an exit of the app's own, then to the frame it goes to
  // over the time macOS gives, in step with its menu bar and Space; under Reduce Motion at once.
  func window(_ window: NSWindow, startCustomAnimationToExitFullScreenWithDuration duration: TimeInterval) {
    let target = beginExit()
    styleMask.remove(.fullScreen)
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    exitMotion = WindowMotion(self, along: FramePath(from: frame, to: target, duration: reduced ? 0 : duration))
  }

  // On the way out, every frame of the move is the window's own: kept to the screen, the frames would alternate with
  // the screen's constrained ones.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frames.exitFrame == nil ? super.constrainFrameRect(frameRect, to: screen) : frameRect
  }

  func windowDidExitFullScreen(_ notification: Notification) {
    landed()
    measureButtons()
  }

  // Refused once Echo's way out had begun, the window goes back to full screen as it was.
  func windowDidFailToExitFullScreen(_ window: NSWindow) {
    if let exitMotion {
      exitMotion.undo()
      styleMask.insert(.fullScreen)
    }
    landed()
  }

  func windowDidChangeScreen(_ notification: Notification) {
    settleEdges()
  }

  /// Settles the screen's edges for whether the person controls the other Mac.
  func settleEdges() {
    controller.settleEdges(isFullScreen: styleMask.contains(.fullScreen), isOnActiveSpace: isOnActiveSpace)
  }

  /// Draws the state now, and lays it out and draws it at once with no animation, so the window is whole in this turn.
  func settle() {
    var still = Transaction()
    still.disablesAnimations = true
    withTransaction(still) {
      draw(controller.state)
      contentView?.layoutSubtreeIfNeeded()
    }
    displayIfNeeded()
  }

  // The way out of full screen begins, once, whichever call macOS makes first: the frame the window goes to is chosen,
  // its picture's size there told ahead, and the layout it goes to drawn at once.
  private func beginExit() -> CGRect {
    if let target = frames.exitFrame {
      return target
    }
    pane.holdReports(.fullScreen)
    let target = chooseExitFrame()
    controller.leaveFullScreen(from: contentLayoutSize, to: contentRect(forFrameRect: target).size)
    settle()
    return target
  }

  /// Ends whatever change the window was on, as it closes or comes back: nothing stays covered or held.
  func endAnyScreenChange() {
    exitMotion?.stop()
    exitMotion = nil
    controller.endScreenChange(isFullScreen: styleMask.contains(.fullScreen), band: .zero)
    frames.abandonExit()
    pane.releaseReports(.fullScreen)
  }

  /// The band a title bar that stays in full screen covers: the layout rect falls that much short of the content.
  func measureBand() {
    controller.measureFullScreenBand(band)
  }

  // Landed: out of full screen, at the frame it went to, whose size was told ahead, should macOS land it before the
  // last refresh of the way out or leave without Echo's way, as when its screen goes; laid out there; then whatever
  // landing asks, which holds the picture's size for a move of its own before the change's hold goes.
  private func landed() {
    exitMotion?.stop()
    exitMotion = nil
    if !styleMask.contains(.fullScreen), let target = frames.exitFrame, frame != target {
      setFrame(target, display: true)
    }
    controller.resized(to: contentLayoutSize)
    controller.endScreenChange(isFullScreen: styleMask.contains(.fullScreen), band: band)
    settle()
    afterLanding()
    pane.releaseReports(.fullScreen)
    settleEdges()
  }

  private var band: CGFloat {
    styleMask.contains(.fullScreen) ? frame.height - contentLayoutRect.height : .zero
  }

  /// The number of the screen the window is on.
  var screenNumber: UInt32? {
    (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
  }
}
