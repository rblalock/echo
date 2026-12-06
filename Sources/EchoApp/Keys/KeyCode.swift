/// Key codes the app itself acts on, as AppKit's events, the event tap and macOS's own shortcuts give them: where a
/// key is on the keyboard, whatever it types.
nonisolated enum KeyCode {
  /// Escape: alone, answers or puts away what is over the card, and stops recording a shortcut; with ⌘, the control
  /// shortcut Echo starts with.
  static let escape: UInt16 = 53
  static let tab: UInt16 = 48
  /// ↑ and ↓: in Settings, the section before or after.
  static let up: UInt16 = 126
  static let down: UInt16 = 125
  static let space: UInt16 = 49
  /// The key left of 1, ` on an ANSI keyboard.
  static let grave: UInt16 = 50
  static let c: UInt16 = 8
  static let d: UInt16 = 2
  static let f: UInt16 = 3
  static let q: UInt16 = 12
  static let slash: UInt16 = 44
  /// 3, 4 and 5 on the number row, macOS's screenshot keys.
  static let screenshots: [UInt16] = [20, 21, 23]
  static let arrows: Set<UInt16> = [123, 124, 125, 126]
  static let f1: UInt16 = 122
  static let f5: UInt16 = 96
  /// F1 to F8, then the rest to F20.
  static let functionKeys: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100]
  static let laterFunctionKeys: Set<UInt16> = [101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
  /// Help, Home, Page Up, Forward Delete, End and Page Down.
  static let navigation: Set<UInt16> = [114, 115, 116, 117, 119, 121]
  /// The number pad's keys, which type what the number row and others type.
  static let keypad: Set<UInt16> = [65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92]

  /// Whether a key's events carry Fn whether or not Fn is held: the function keys, the arrows and the keys above them.
  ///
  /// - Parameter code: The key's code.
  /// - Returns: Whether it does.
  static func carriesFunction(_ code: UInt16) -> Bool {
    arrows.contains(code) || functionKeys.contains(code) || laterFunctionKeys.contains(code)
      || navigation.contains(code)
  }
}
