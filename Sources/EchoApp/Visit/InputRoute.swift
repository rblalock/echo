import EchoUI

/// When the person's input goes to the other Mac: only during a visit, while controlling, with the window key, a live
/// picture, and nothing over it.
enum InputRoute {
  /// Which keys the tap catches.
  enum Caught: Equatable {
    /// None: the window isn't in front, or shows no Mac that can be controlled.
    case nothing
    /// The control shortcut alone, so no other app's shortcut takes it first.
    case toggle
    /// Every key, macOS's own shortcuts too.
    case everything
  }

  /// Whether input goes to the other Mac now. The picture's view hears the pointer by where it is, not by what is
  /// drawn over it, so while the sidebar or the prompt covers the picture, or the window is changing Space, nothing
  /// goes.
  ///
  /// - Parameters:
  ///   - focus: Whether the window has the person: key, on the Space on screen, this Mac at its screen.
  ///   - chrome: What the window shows of the visit; nil while there is none.
  ///   - covered: Whether the sidebar or the switch prompt is over the picture, or the window is changing Space.
  /// - Returns: Whether keys, clicks and the clipboard go to the other Mac.
  static func isControlling(_ focus: WindowFocus, _ chrome: ViewerChromeState?, covered: Bool) -> Bool {
    guard let chrome else {
      return false
    }
    return focus.hasPerson && !covered && chrome.mode == .controlling && chrome.hasPicture && chrome.reconnecting == nil
      && chrome.message == nil
  }

  /// Which keys the tap catches: the control shortcut while the window is in front with a Mac that can be controlled,
  /// watching or controlling, and every key while controlling when the person lets Echo take macOS's shortcuts too.
  /// The shortcut is caught too while a paused picture would bring control back, so it can be given back, and while
  /// the picture is covered.
  ///
  /// - Parameters:
  ///   - focus: Whether the window has the person.
  ///   - chrome: What the window shows of the visit; nil while there is none, when nothing is caught.
  ///   - systemShortcuts: Whether system shortcuts go to the other Mac.
  ///   - covered: Whether the sidebar or the switch prompt is over the picture, or the window is changing Space.
  /// - Returns: What the tap catches.
  static func caught(_ focus: WindowFocus, _ chrome: ViewerChromeState?, systemShortcuts: Bool, covered: Bool) -> Caught
  {
    guard let chrome else {
      return .nothing
    }
    if isControlling(focus, chrome, covered: covered) {
      return systemShortcuts ? .everything : .toggle
    }
    return focus.hasPerson && chrome.hasPicture && (chrome.canControl || chrome.controlReturns) ? .toggle : .nothing
  }
}
