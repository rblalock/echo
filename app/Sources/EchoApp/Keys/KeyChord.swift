import Carbon.HIToolbox
import EchoWire

/// A key by where it is on the keyboard, with the modifiers held, as macOS keeps its own shortcuts and the event tap
/// sees keys: Caps Lock never counts, and Fn only on a key whose events don't carry it anyway, as ⌃fn F does.
nonisolated struct KeyChord: Hashable, Sendable {
  /// The modifiers a chord can have.
  static let chordModifiers: Modifiers = [.control, .option, .shift, .command, .function]

  // Carbon's modifier bits, as macOS's own shortcuts are listed with them.
  private static let carbon: [(bit: Int, modifier: Modifiers)] = [
    (cmdKey, .command), (shiftKey, .shift), (optionKey, .option), (controlKey, .control),
    (Int(kEventKeyModifierFnMask), .function),
  ]

  /// The key's code.
  let keyCode: UInt16
  /// The modifiers held with it.
  let modifiers: Modifiers

  /// Creates the chord, keeping only the modifiers that tell it apart.
  ///
  /// - Parameters:
  ///   - keyCode: The key's code.
  ///   - modifiers: The modifiers held.
  init(keyCode: UInt16, modifiers: Modifiers) {
    self.keyCode = keyCode
    let counted = KeyCode.carriesFunction(keyCode) ? Self.chordModifiers.subtracting(.function) : Self.chordModifiers
    self.modifiers = modifiers.intersection(counted)
  }

  /// A chord as macOS lists its own shortcuts: a key code and Carbon's modifier bits.
  ///
  /// - Parameters:
  ///   - code: The key's code; one past a key's, as for a shortcut with no key, makes none.
  ///   - carbonModifiers: Carbon's modifier bits.
  /// - Returns: The chord, if it names a key.
  static func carbon(code: Int, modifiers carbonModifiers: Int) -> KeyChord? {
    guard let keyCode = UInt16(exactly: code), keyCode < UInt16.max else {
      return nil
    }
    let modifiers = carbon.reduce(into: Modifiers()) { result, pair in
      if carbonModifiers & pair.bit != 0 {
        result.insert(pair.modifier)
      }
    }
    return KeyChord(keyCode: keyCode, modifiers: modifiers)
  }
}
