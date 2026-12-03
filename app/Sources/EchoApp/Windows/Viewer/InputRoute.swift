import EchoUI

/// When the person's input goes to the other Mac: only while controlling, with the window key and a live picture.
enum InputRoute {
  /// Whether input goes to the other Mac now.
  ///
  /// - Parameters:
  ///   - isKey: Whether the viewer window is key.
  ///   - chrome: What the window shows.
  /// - Returns: Whether keys, clicks and the clipboard go to the other Mac.
  static func isControlling(isKey: Bool, _ chrome: ViewerChromeState) -> Bool {
    isKey && chrome.mode == .controlling && chrome.hasPicture && chrome.reconnecting == nil && chrome.message == nil
  }
}
