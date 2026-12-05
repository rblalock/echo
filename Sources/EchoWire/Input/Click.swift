/// A pointer button went down or up, where the pointer is.
public struct Click: WireMessage {
  static let kind: UInt8 = 4
  // macOS numbers up to 32 buttons.
  static let buttons: ClosedRange<UInt8> = 0...31
  /// The primary button's number.
  public static let primary: UInt8 = 0

  /// The button's number as macOS counts them: 0 the primary, 1 the secondary, 2 the middle, then back, forward and
  /// the rest.
  public let button: UInt8
  /// Whether it went down; up otherwise.
  public let down: Bool
  /// Which click in a row this is: 1, or 2 for a double click.
  public let count: UInt8
  /// Across the display, as in ``Pointer``.
  public let x: UInt16
  /// Down the display, as in ``Pointer``.
  public let y: UInt16
  /// When the viewer sent it, in nanoseconds of its host time: zero until ``InputMessage/stamped(_:)`` stamps it as
  /// it is queued, so the shared Mac can tell input held up by a stall from input sent now.
  public var sent: UInt64 = 0

  /// Creates a click; fails for a button macOS doesn't number or a count of 0.
  ///
  /// - Parameters:
  ///   - button: The button's number.
  ///   - down: Whether it went down.
  ///   - count: Which click in a row this is.
  ///   - x: Across the display.
  ///   - y: Down the display.
  public init?(button: UInt8, down: Bool, count: UInt8, x: UInt16, y: UInt16) {
    guard Self.buttons.contains(button), count > 0 else {
      return nil
    }
    self.button = button
    self.down = down
    self.count = count
    self.x = x
    self.y = y
  }

  init(from reader: inout ByteReader) throws(WireError) {
    button = try reader.u8()
    down = try reader.flag()
    count = try reader.u8()
    x = try reader.u16()
    y = try reader.u16()
    sent = try reader.u64()
    guard Self.buttons.contains(button), count > 0 else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(button)
    writer.flag(down)
    writer.u8(count)
    writer.u16(x)
    writer.u16(y)
    writer.u64(sent)
  }
}
