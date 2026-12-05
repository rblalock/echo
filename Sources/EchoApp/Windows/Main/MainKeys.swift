import EchoUI

/// Keys the main window answers itself, before its content sees them.
enum MainKeys {
  /// What a key does: Esc, alone, answers Stay on the switch prompt, else puts away the sidebar shown over the card.
  ///
  /// - Parameters:
  ///   - keyCode: The key's code.
  ///   - hasModifiers: Whether ⌘, ⌃ or ⌥ is held.
  ///   - prompting: Whether the switch prompt asks.
  ///   - overlayShown: Whether the sidebar shows over the card.
  /// - Returns: The event, or nil when the key goes on to the content.
  static func event(keyCode: UInt16, hasModifiers: Bool, prompting: Bool, overlayShown: Bool) -> MainEvent? {
    guard keyCode == KeyCode.escape, !hasModifiers else {
      return nil
    }
    if prompting {
      return .stay
    }
    return overlayShown ? .dismissSidebarOverlay : nil
  }
}
