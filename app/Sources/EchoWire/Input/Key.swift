/// A physical key went down or up on the viewer. The shared Mac's own layout makes the character.
public struct Key: WireMessage {
  static let kind: UInt8 = 2

  /// The key's code on the keyboard, as macOS numbers keys: the same key whatever the layout.
  public let code: UInt16
  /// Whether it went down; up otherwise.
  public let down: Bool
  /// The modifiers held with it.
  public let modifiers: Modifiers
  /// When the viewer sent it, in nanoseconds of its host time: zero until ``InputMessage/stamped(_:)`` stamps it as
  /// it is queued, so the shared Mac can tell input held up by a stall from input sent now.
  public var sent: UInt64 = 0

  /// Creates a key event; fails for modifiers this version doesn't define.
  ///
  /// - Parameters:
  ///   - code: The key's code.
  ///   - down: Whether it went down.
  ///   - modifiers: The modifiers held.
  public init?(code: UInt16, down: Bool, modifiers: Modifiers) {
    guard Modifiers.known.isSuperset(of: modifiers) else {
      return nil
    }
    self.code = code
    self.down = down
    self.modifiers = modifiers
  }

  init(from reader: inout ByteReader) throws(WireError) {
    code = try reader.u16()
    down = try reader.flag()
    modifiers = Modifiers(rawValue: try reader.u8())
    sent = try reader.u64()
    guard Modifiers.known.isSuperset(of: modifiers) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u16(code)
    writer.flag(down)
    writer.u8(modifiers.rawValue)
    writer.u64(sent)
  }
}
