import EchoUI

/// When the person's input goes to the other Mac: only while controlling, with the window key and a live picture.
enum InputRoute {
  /// Which keys the tap catches.
  enum Caught: Equatable {
    /// None: the window isn't in front, or shows no Mac that can be controlled.
    case nothing
    /// ⌘Esc alone, so no other app's shortcut takes it first.
    case toggle
    /// Every key, macOS's own shortcuts too.
    case everything
  }

  /// Whether input goes to the other Mac now.
  ///
  /// - Parameters:
  ///   - isKey: Whether the viewer window is key.
  ///   - chrome: What the window shows.
  /// - Returns: Whether keys, clicks and the clipboard go to the other Mac.
  static func isControlling(isKey: Bool, _ chrome: ViewerChromeState) -> Bool {
    isKey && chrome.mode == .controlling && chrome.hasPicture && chrome.reconnecting == nil && chrome.message == nil
  }

  /// Which keys the tap catches: ⌘Esc while the window is in front with a Mac that can be controlled, watching or
  /// controlling, and every key while controlling when the person lets Echo take macOS's shortcuts too. ⌘Esc is caught
  /// too while a paused picture would bring control back, so it can be given back.
  ///
  /// - Parameters:
  ///   - isKey: Whether the viewer window is key.
  ///   - chrome: What the window shows.
  ///   - systemShortcuts: Whether system shortcuts go to the other Mac.
  /// - Returns: What the tap catches.
  static func caught(isKey: Bool, _ chrome: ViewerChromeState, systemShortcuts: Bool) -> Caught {
    if isControlling(isKey: isKey, chrome) {
      return systemShortcuts ? .everything : .toggle
    }
    return isKey && chrome.hasPicture && (chrome.canControl || chrome.controlReturns) ? .toggle : .nothing
  }
}
