import EchoUI

/// Keys Settings answers itself, as its sidebar's list did: ↑ and ↓ turn to the section before or after.
enum SettingsKeys {
  /// The section a key turns to: ↑ or ↓ alone, while no shortcut is being recorded, the one before or after, staying at
  /// either end.
  ///
  /// - Parameters:
  ///   - keyCode: The key's code.
  ///   - hasModifiers: Whether ⌘, ⌃, ⌥ or ⇧ is held.
  ///   - recording: Whether the control shortcut is being recorded, which takes every key.
  ///   - section: The section shown.
  /// - Returns: The section to turn to, or nil when the key goes on to the content.
  static func section(
    keyCode: UInt16,
    hasModifiers: Bool,
    recording: Bool,
    from section: SettingsSection
  ) -> SettingsSection? {
    guard !hasModifiers, !recording else {
      return nil
    }
    let all = SettingsSection.allCases
    guard let index = all.firstIndex(of: section) else {
      return nil
    }
    switch keyCode {
    case KeyCode.up: return all[max(index - 1, all.startIndex)]
    case KeyCode.down: return all[min(index + 1, all.endIndex - 1)]
    default: return nil
    }
  }
}
