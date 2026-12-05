import CoreGraphics
import EchoWire

/// The main window's own frames, kept in this one place: the frame from before a visit's picture grew it, given back
/// as the visit ends; the frame it is moving to, so a frame taken meanwhile is where it comes to rest, never one half
/// way; and the frame it goes to out of full screen, with the display that frame was chosen for.
struct WindowFrames: Equatable {
  /// The frame from before a visit's picture grew the window.
  private(set) var beforeVisit: CGRect?
  /// The frame the window is moving to, while it moves.
  private(set) var moving: CGRect?
  /// The frame the window goes to out of full screen, from will-exit to landing (``WindowHome``).
  private(set) var exitFrame: CGRect?
  // The display that frame was chosen for.
  private var homeDisplay: DisplayInfo?

  /// Where the window comes to rest: where it is going while it moves, else where it is.
  ///
  /// - Parameter frame: The window's frame now.
  /// - Returns: The frame it rests at.
  func resting(_ frame: CGRect) -> CGRect {
    moving ?? frame
  }

  /// The window grows to `target` for a visit's picture, keeping the frame from before the visit if it has none yet.
  ///
  /// - Parameters:
  ///   - frame: The window's frame now.
  ///   - target: The frame it grows to.
  mutating func grow(from frame: CGRect, to target: CGRect) {
    beforeVisit = beforeVisit ?? resting(frame)
    moving = target
  }

  /// The visit ended: the frame from before it, while that lies whole on the screen, is where the window goes back to.
  /// The frame is spent either way.
  ///
  /// - Parameter visible: The visible frame of the window's screen.
  /// - Returns: The frame to go back to, if any.
  mutating func goBack(within visible: CGRect?) -> CGRect? {
    guard let before = beforeVisit else {
      return nil
    }
    beforeVisit = nil
    guard let visible, visible.contains(before) else {
      return nil
    }
    moving = before
    return before
  }

  /// The window reached `target`.
  ///
  /// - Parameter target: The frame it moved to.
  mutating func arrive(at target: CGRect) {
    if moving == target {
      moving = nil
    }
  }

  /// The window sets off out of full screen: the frame it goes to, in one motion. With a visit, the frame from before
  /// full screen in the picture's shape (``WindowHome``), a visit that began in full screen taking that frame as its
  /// frame from before; with the visit ended, the frame from before it, while that lies whole on the screen. Asking
  /// again, as after a refused exit, answers the same.
  ///
  /// - Parameters:
  ///   - given: The frame from before full screen.
  ///   - visible: The visible frame of the screen it leaves to.
  ///   - display: The display on the stage at Fit, if a picture shows there at Fit.
  ///   - hasVisit: Whether a visit's picture is on the card.
  /// - Returns: The frame to go to.
  mutating func chooseExitFrame(given: CGRect, visible: CGRect, display: DisplayInfo?, hasVisit: Bool) -> CGRect {
    homeDisplay = display
    if display != nil, beforeVisit == nil {
      beforeVisit = given
    }
    let home =
      if !hasVisit, let beforeVisit, visible.contains(beforeVisit) {
        beforeVisit
      } else {
        WindowHome.frame(given: given, visible: visible, display: display)
      }
    exitFrame = home
    return home
  }

  /// The window has landed from full screen, in it or out of it, or closed: what it does, with the visit as it shows
  /// now. Out of full screen it is already at the frame it went to.
  ///
  /// - Parameters:
  ///   - isFullScreen: Whether it is in full screen now, as after a refused exit.
  ///   - display: The display on the stage at Fit now, if any.
  ///   - hasVisit: Whether a visit's picture is on the card now.
  /// - Returns: What it does.
  mutating func land(isFullScreen: Bool, display: DisplayInfo?, hasVisit: Bool) -> WindowLanding {
    let chosenFor = homeDisplay
    let wentTo = exitFrame
    homeDisplay = nil
    exitFrame = nil
    guard !isFullScreen else {
      return .stay
    }
    guard hasVisit else {
      // Gone straight to the frame from before the visit, it is spent; a visit that ended on the way goes back now.
      guard let beforeVisit, beforeVisit == wentTo else {
        return .goBack
      }
      self.beforeVisit = nil
      return .stay
    }
    if let display, display.pixelWidth != chosenFor?.pixelWidth || display.pixelHeight != chosenFor?.pixelHeight {
      return .grow(display)
    }
    return .stay
  }

  /// The window closed or came back with a change of full screen still under way: nothing of it is kept.
  mutating func abandonExit() {
    exitFrame = nil
    homeDisplay = nil
  }
}
