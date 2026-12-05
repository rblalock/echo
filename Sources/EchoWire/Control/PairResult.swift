/// What the person at the shared Mac decided about pairing.
public struct PairResult: WireMessage {
  static let kind: UInt8 = 6

  /// Whether the person allowed it.
  public var allowed: Bool

  /// Creates the result.
  ///
  /// - Parameter allowed: Whether the person allowed it.
  public init(allowed: Bool) {
    self.allowed = allowed
  }

  init(from reader: inout ByteReader) throws(WireError) {
    allowed = try reader.flag()
  }

  func write(to writer: inout ByteWriter) {
    writer.flag(allowed)
  }
}
