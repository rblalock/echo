/// The pointer moved, as a fraction of the shown display, so it lands on the same spot at any size.
public struct Pointer: WireMessage {
  static let kind: UInt8 = 3
  /// The far edge's value: positions are fractions of the display, from 0 to this.
  public static let scale = Double(UInt16.max)

  /// Across the display, 0 at the left edge to 65,535 at the right.
  public let x: UInt16
  /// Down the display, 0 at the top to 65,535 at the bottom.
  public let y: UInt16
  /// The buttons held, which make the move a drag.
  public let buttons: PointerButtons
  /// When the viewer sent it, in nanoseconds of its host time: zero until ``InputMessage/stamped(_:)`` stamps it as
  /// it is queued, so the shared Mac can tell input held up by a stall from input sent now.
  public var sent: UInt64 = 0

  /// Creates a move; fails for buttons this version doesn't define.
  ///
  /// - Parameters:
  ///   - x: Across the display.
  ///   - y: Down the display.
  ///   - buttons: The buttons held.
  public init?(x: UInt16, y: UInt16, buttons: PointerButtons) {
    guard PointerButtons.known.isSuperset(of: buttons) else {
      return nil
    }
    self.x = x
    self.y = y
    self.buttons = buttons
  }

  init(from reader: inout ByteReader) throws(WireError) {
    x = try reader.u16()
    y = try reader.u16()
    buttons = PointerButtons(rawValue: try reader.u8())
    sent = try reader.u64()
    guard PointerButtons.known.isSuperset(of: buttons) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u16(x)
    writer.u16(y)
    writer.u8(buttons.rawValue)
    writer.u64(sent)
  }
}
