import EchoWire

/// The characters AppKit gives keys that type nothing to read, as a menu's key equivalent has them, and how macOS
/// writes keys and modifiers.
nonisolated enum KeyCharacters {
  static let escape = "\u{1b}"
  /// F1 to F35, in order.
  static let firstFunctionKey: UInt32 = 0xF704
  static let lastFunctionKey: UInt32 = 0xF726

  /// The name or symbol macOS writes for each key that has one.
  static let names: [String: String] = [
    escape: "Esc", " ": "Space", "\t": "⇥", "\r": "↩", "\u{3}": "⌤", "\u{7f}": "⌫", "\u{F728}": "⌦",
    "\u{F700}": "↑", "\u{F701}": "↓", "\u{F702}": "←", "\u{F703}": "→", "\u{F729}": "↖", "\u{F72B}": "↘",
    "\u{F72C}": "⇞", "\u{F72D}": "⇟", "\u{F746}": "Help", "\u{F727}": "Insert", "\u{F739}": "⌧",
  ]
  /// What a number pad key is written after, so it never reads as the number row's.
  static let keypad = "Keypad "

  /// The modifiers in the order macOS writes them: "fn⌃⌥⇧⌘".
  ///
  /// - Parameter modifiers: The modifiers.
  /// - Returns: Their symbols.
  static func symbols(_ modifiers: Modifiers) -> String {
    symbolList(modifiers)
      .joined()
  }

  /// Each modifier's symbol, in the order macOS writes them: "fn", "⌃", "⌥", "⇧", "⌘".
  ///
  /// - Parameter modifiers: The modifiers.
  /// - Returns: Their symbols, one each.
  static func symbolList(_ modifiers: Modifiers) -> [String] {
    let order: [(modifier: Modifiers, symbol: String)] = [
      (.function, "fn"), (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
    ]
    return order.filter { modifiers.contains($0.modifier) }
      .map(\.symbol)
  }

  /// A key as macOS writes it: a name or symbol for a key that types nothing to read, F and its number for a function
  /// key, else its character, after "Keypad " on the number pad.
  ///
  /// - Parameters:
  ///   - character: The key's character with no modifier applied.
  ///   - keyCode: The key's code.
  /// - Returns: The key's name.
  static func name(_ character: String, keyCode: UInt16) -> String {
    if let name = names[character] {
      return name
    }
    let functionKeys = firstFunctionKey...lastFunctionKey
    if let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1,
      functionKeys.contains(scalar.value)
    {
      return "F\(scalar.value - firstFunctionKey + 1)"
    }
    return (KeyCode.keypad.contains(keyCode) ? keypad : "") + character.uppercased()
  }
}
