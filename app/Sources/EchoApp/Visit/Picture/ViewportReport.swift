import EchoWire

/// When the picture's viewport is told to the other Mac, which restarts its picture at that size: never the same one
/// twice, and none while held, as while the window is being resized, after which the size it went to is told once. A
/// picture asked for again while held is asked for once every hold is let go.
struct ViewportReport: Equatable {
  private var reported: Viewport?
  private var holds: Set<ViewportHold> = []
  private var askedWhileHeld = false

  /// A new session knows no size yet: the next viewport is told, whatever it is.
  mutating func newSession() {
    reported = nil
  }

  /// A new visit tells its viewport afresh and forgets what the last asked for; what holds the viewport, as the window
  /// on its way into full screen, still holds it.
  mutating func newVisit() {
    reported = nil
    askedWhileHeld = false
  }

  /// The picture is asked for again at its size now, which tells the same viewport again; while held, once let go.
  mutating func ask() {
    if !holds.isEmpty {
      askedWhileHeld = true
    } else {
      reported = nil
    }
  }

  /// Holds what is told, for `reason`, until it is let go.
  ///
  /// - Parameter reason: Why it waits.
  mutating func hold(_ reason: ViewportHold) {
    holds.insert(reason)
  }

  /// Lets go of `reason`; once nothing holds it, the next viewport is told if it changed, or if the picture was asked
  /// for meanwhile.
  ///
  /// - Parameter reason: Why it waited.
  mutating func release(_ reason: ViewportHold) {
    holds.remove(reason)
    if holds.isEmpty, askedWhileHeld {
      askedWhileHeld = false
      reported = nil
    }
  }

  /// The viewport to tell the other Mac now, if any.
  ///
  /// - Parameter viewport: The picture's viewport as it stands.
  /// - Returns: It, when it is to be told; nil while held, when it was told already, or when it is empty.
  mutating func next(_ viewport: Viewport) -> Viewport? {
    guard holds.isEmpty, viewport != reported, viewport.width > 0, viewport.height > 0 else {
      return nil
    }
    reported = viewport
    return viewport
  }

  /// Tells the viewport the picture is on its way to, held or not, so the other Mac starts its picture once, at that
  /// size, while the window goes there.
  ///
  /// - Parameter viewport: The viewport it goes to.
  /// - Returns: The viewport to tell, if any.
  mutating func ahead(_ viewport: Viewport) -> Viewport? {
    guard viewport != reported, viewport.width > 0, viewport.height > 0 else {
      return nil
    }
    askedWhileHeld = false
    reported = viewport
    return viewport
  }
}
