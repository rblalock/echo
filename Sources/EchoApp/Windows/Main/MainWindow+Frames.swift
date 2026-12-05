import AppKit
import EchoUI
import EchoWire

/// The window's own frame, moved for the picture (``WindowFrames``): grown to a picture of a new shape, given back the
/// frame from before a visit as it ends, and taken out of full screen straight to the frame it goes to. Every move
/// that fits the window to its picture holds the picture's size from the first to the last, as that size was told
/// before the window set off.
extension MainWindow {
  /// A picture of a new shape takes the window's shape for it (``WindowShape``) round where the window rests. Its size
  /// is told before the window sets off, so the other Mac starts its picture once, at that size, and the window grows
  /// in the same moment the sidebar slides away for the picture. In full screen, or on the way, the picture keeps the
  /// screen; the window takes the shape as it leaves.
  ///
  /// - Parameter display: The display shown.
  func grow(to display: DisplayInfo) {
    guard !styleMask.contains(.fullScreen), controller.session.fullScreen.hasLanded,
      let shape = WindowShape(display: display), let visible = screen?.visibleFrame
    else {
      return
    }
    let target = shape.frame(for: display, around: frames.resting(frame), within: visible)
    frames.grow(from: frame, to: target)
    fit(to: target) {}
    controller.tellPictureAhead(content: contentRect(forFrameRect: target).size)
  }

  /// With no visit on the card, the window goes back to the frame it had before the last one, while that lies whole on
  /// the screen it is on now. In full screen, or on the way, that frame waits for the window to leave.
  func goBack() {
    guard pane.display == nil, !styleMask.contains(.fullScreen), controller.session.fullScreen.hasLanded,
      let target = frames.goBack(within: screen?.visibleFrame)
    else {
      return
    }
    move(to: target) {}
  }

  /// Chooses where the window goes out of full screen
  /// (``WindowFrames/chooseExitFrame(given:visible:display:hasVisit:)``): from the frame it had before full screen, on
  /// the visible part of the screen it was on, as remembered, since in full screen that screen shows none of its menu
  /// bar and Dock. Should the window be on another screen by then, as when that one went, it is on a desktop of the
  /// other, whose visible part is as it shows.
  ///
  /// - Returns: The frame.
  func chooseExitFrame() -> CGRect {
    let fullScreen = controller.session.fullScreen
    let sameScreen = fullScreen.screenBeforeFullScreen == screenNumber
    let visible = (sameScreen ? fullScreen.visibleBeforeFullScreen : nil) ?? screen?.visibleFrame ?? frame
    return frames.chooseExitFrame(
      given: fullScreen.frameBeforeFullScreen ?? frame,
      visible: visible,
      display: pane.displayAtFit,
      hasVisit: pane.display != nil
    )
  }

  /// The window has landed from full screen: it grows to a picture that changed shape on the way, or goes back to the
  /// frame from before a visit that ended on the way.
  func afterLanding() {
    let landing = frames.land(
      isFullScreen: styleMask.contains(.fullScreen),
      display: pane.displayAtFit,
      hasVisit: pane.display != nil
    )
    switch landing {
    case .grow(let display):
      grow(to: display)
    case .goBack:
      goBack()
    case .stay:
      break
    }
  }

  /// Moves the window to `target` to fit its picture, holding the picture's size from the first such move to the last.
  ///
  /// - Parameters:
  ///   - target: The frame it goes to.
  ///   - done: Called once it is there.
  func fit(to target: CGRect, then done: @escaping @MainActor () -> Void) {
    if fitting == 0 {
      pane.holdReports(.fitting)
    }
    fitting += 1
    move(to: target) { [weak self] in
      guard let self else {
        return
      }
      done()
      fitting -= 1
      if fitting == 0 {
        pane.releaseReports(.fitting)
      }
    }
  }

  /// Moves the window to `target` on the sidebar's slide, then calls `done`.
  ///
  /// - Parameters:
  ///   - target: The frame it goes to.
  ///   - done: Called once it is there.
  func move(to target: CGRect, then done: @escaping @MainActor () -> Void) {
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.slideDuration
      context.timingFunction = .strong
      let animator = animator()
      animator.setFrame(target, display: true)
    } completionHandler: {
      MainActor.assumeIsolated { [weak self] in
        self?.frames.arrive(at: target)
        done()
      }
    }
  }
}
