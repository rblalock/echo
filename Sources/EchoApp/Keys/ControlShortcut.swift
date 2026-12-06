import EchoWire

/// The shortcut that takes control and gives it back: ⌘Esc unless the person chose another in Settings. It stays this
/// Mac's while every other key goes to the other Mac, so it needs ⌘, ⌃ or ⌥, and it can't be one macOS or Echo's own
/// menus already answer. It is told apart by where its key is, as the tap and the picture see keys; its character
/// only names it and shows it in the menu.
nonisolated struct ControlShortcut: Equatable, Sendable {
  /// Why a shortcut can't take control.
  enum Refusal: Equatable, Sendable {
    /// It has no ⌘, ⌃ or ⌥: a bare key, or one with Shift or Fn alone, must reach the other Mac.
    case needsModifier
    /// macOS keeps it for itself, as ⌘Tab and ⌘Space.
    case macOSKeeps
    /// One of Echo's menus already answers it.
    case echoUses
  }

  /// ⌘Esc.
  static let standard = ControlShortcut(keyCode: KeyCode.escape, character: KeyCharacters.escape, modifiers: .command)

  /// The shortcuts macOS keeps on every Mac as it ships, for when the ones it has on can't be read: switching apps and
  /// windows, Spotlight and input sources, Force Quit, locking and logging out, screenshots, the Dock, Mission Control
  /// and Spaces, keyboard access with ⌃ and F1 to F8, mirroring displays, VoiceOver, Help, and the Window menu's Fill
  /// and Center.
  static let macOSFallback: Set<KeyChord> = {
    let kept: [(code: UInt16, modifiers: Modifiers)] = [
      (KeyCode.tab, .command), (KeyCode.tab, [.shift, .command]), (KeyCode.grave, .command),
      (KeyCode.grave, [.shift, .command]), (KeyCode.space, .command), (KeyCode.space, .control),
      (KeyCode.space, [.option, .command]), (KeyCode.space, [.control, .command]),
      (KeyCode.space, [.control, .option]), (KeyCode.escape, [.option, .command]),
      (KeyCode.q, [.control, .command]), (KeyCode.q, [.shift, .command]), (KeyCode.q, [.option, .shift, .command]),
      (KeyCode.d, [.option, .command]), (KeyCode.d, [.control, .command]), (KeyCode.slash, [.shift, .command]),
      (KeyCode.f, [.function, .control]), (KeyCode.c, [.function, .control]), (KeyCode.f1, .command),
      (KeyCode.f5, .command), (KeyCode.f5, [.option, .command]),
    ]
    let screenshots = KeyCode.screenshots.map { (code: $0, modifiers: Modifiers([.shift, .command])) }
    let toClipboard = KeyCode.screenshots.map { (code: $0, modifiers: Modifiers([.control, .shift, .command])) }
    let spaces = KeyCode.arrows.map { (code: $0, modifiers: Modifiers.control) }
    let functionRow = KeyCode.functionKeys.map { (code: $0, modifiers: Modifiers.control) }
    let all = kept + screenshots + toClipboard + spaces + functionRow
    return Set(all.map { KeyChord(keyCode: $0.code, modifiers: $0.modifiers) })
  }()

  /// The key's code, as AppKit's and the event tap's events give it.
  let keyCode: UInt16
  /// The key's character with no modifier applied, as a menu's key equivalent has it: "\u{1b}" for Esc, "c" for C.
  let character: String
  /// The modifiers held with it: Caps Lock never, and Fn only on a key whose events don't carry it anyway.
  let modifiers: Modifiers

  /// Creates a shortcut, keeping only the modifiers that tell it apart.
  ///
  /// - Parameters:
  ///   - keyCode: The key's code.
  ///   - character: The key's character with no modifier applied.
  ///   - modifiers: The modifiers held.
  init(keyCode: UInt16, character: String, modifiers: Modifiers) {
    self.keyCode = keyCode
    self.character = character.lowercased()
    self.modifiers = KeyChord(keyCode: keyCode, modifiers: modifiers).modifiers
  }

  /// The shortcut by where its key is.
  var keyChord: KeyChord {
    KeyChord(keyCode: keyCode, modifiers: modifiers)
  }

  /// Why the shortcut can't take control, or nil when it can.
  ///
  /// - Parameter macOSKeeps: The shortcuts macOS has on now; empty when they can't be read, as then the ones it ships
  ///   with stand in.
  /// - Returns: The refusal.
  func refusal(macOSKeeps: Set<KeyChord>) -> Refusal? {
    if modifiers.isDisjoint(with: [.command, .control, .option]) {
      return .needsModifier
    }
    if macOSKeeps.contains(keyChord) || Self.macOSFallback.contains(keyChord) {
      return .macOSKeeps
    }
    guard character.count == 1, let key = character.first else {
      return nil
    }
    return MenuKeys.chords.contains(MenuChord(key, modifiers)) ? .echoUses : nil
  }

  /// Whether a key going down or up is this shortcut, whatever Caps Lock is, and Fn on a key that carries it.
  ///
  /// - Parameters:
  ///   - code: The key's code.
  ///   - modifiers: The modifiers held.
  /// - Returns: Whether it is.
  func matches(_ code: UInt16, _ modifiers: Modifiers) -> Bool {
    KeyChord(keyCode: code, modifiers: modifiers) == keyChord
  }

  /// The shortcut as a menu or help writes it: "⌘Esc", "⌃⌥C".
  var shown: String {
    KeyCharacters.symbols(modifiers) + KeyCharacters.name(character, keyCode: keyCode)
  }

  /// The shortcut as a key cap writes it, the key apart from its modifiers: "⌘ Esc".
  var capped: String {
    KeyCharacters.symbols(modifiers) + " " + KeyCharacters.name(character, keyCode: keyCode)
  }

  /// The shortcut as keys on a keyboard, one for each modifier and one for the key: "⌘", "Esc".
  var keys: [String] {
    KeyCharacters.symbolList(modifiers) + [KeyCharacters.name(character, keyCode: keyCode)]
  }
}

// Kept in the app's user defaults: the modifiers by their bits.
extension ControlShortcut: Codable {
  private enum CodingKeys: String, CodingKey {
    case keyCode
    case character
    case modifiers
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      keyCode: try container.decode(UInt16.self, forKey: .keyCode),
      character: try container.decode(String.self, forKey: .character),
      modifiers: Modifiers(rawValue: try container.decode(UInt8.self, forKey: .modifiers))
    )
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(keyCode, forKey: .keyCode)
    try container.encode(character, forKey: .character)
    try container.encode(modifiers.rawValue, forKey: .modifiers)
  }
}
