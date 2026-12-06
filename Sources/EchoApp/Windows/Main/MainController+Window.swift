import AppKit

/// What the window tells the controller of itself: coming on screen and closing, its size, being key and being seen,
/// which reach a visit's picture.
extension MainController {
  /// The window came on screen for the first time since it was closed: the permissions this Mac's row speaks of are
  /// followed until it closes.
  func presented() {
    permissions.begin()
  }

  /// The window was brought forward: it looks for the other Macs, which does nothing while a look is under way.
  func lookForMacs() {
    echo.lookForMacs()
  }

  /// The window closed: a visit on it ends, its let go first, without asking; the permissions are no longer followed
  /// for it, a name being changed is kept as it shows, and the sidebar over the card goes.
  func closed() {
    if visit != nil {
      echo.viewer?.disconnect()
    }
    permissions.end()
    keepLook()
    var next = session
    next.sidebar = next.sidebar.dismissed()
    next.switching = nil
    session = next
  }

  /// The window's content took a new size: the sidebar stands beside the card only while there is room.
  ///
  /// - Parameter size: The content's size.
  func resized(to size: CGSize) {
    guard size != session.size else {
      return
    }
    session.size = size
    let fit = session.sidebar.refitted(width: size.width, onStage: onStage)
    if fit != session.sidebar {
      session.sidebar = fit
    }
  }

  /// A live resize began or ended.
  ///
  /// - Parameter resizing: Whether it is under way.
  func setResizing(_ resizing: Bool) {
    if session.isResizing != resizing {
      session.isResizing = resizing
    }
  }

  /// The window became key or stopped being key: input is routed again, and a visit's card learns whether it can be
  /// read.
  ///
  /// - Parameter isKey: Whether the window is key now.
  func keyChanged(isKey: Bool) {
    pane.route()
    echo.viewer?.keyChanged(isKey)
  }

  /// Whether the window can be seen: minimised or wholly covered, a visit's picture pauses.
  ///
  /// - Parameter visible: Whether it can be seen.
  func setVisible(_ visible: Bool) {
    echo.viewer?.showPicture(visible)
  }

  /// The window measured where its buttons end, which the toggle and the header's words keep clear of.
  ///
  /// - Parameter buttons: Their trailing edge and their middle, from the window's top-leading corner.
  func setWindowButtons(_ buttons: CGPoint) {
    if session.windowButtons != buttons {
      session.windowButtons = buttons
    }
  }
}
