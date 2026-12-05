import EchoWire

/// A key as a menu matches it: its character with no modifier applied, and the modifiers held.
nonisolated struct MenuChord: Hashable, Sendable {
  /// The key's character, as a menu item's key equivalent has it: "," or "q".
  let key: Character
  /// The modifiers held with it.
  let modifiers: Modifiers

  /// Creates the chord.
  ///
  /// - Parameters:
  ///   - key: The key's character with no modifier applied.
  ///   - modifiers: The modifiers held, ⌘ alone unless said.
  init(_ key: Character, _ modifiers: Modifiers = .command) {
    self.key = key.lowercased().first ?? key
    self.modifiers = modifiers.intersection([.control, .option, .shift, .command])
  }

  /// The key as a menu item's key equivalent takes it.
  var character: String {
    String(key)
  }

  /// The chord as a menu writes it: "⌘," or "⌃⌘S".
  var shown: String {
    KeyCharacters.symbols(modifiers) + key.uppercased()
  }
}
