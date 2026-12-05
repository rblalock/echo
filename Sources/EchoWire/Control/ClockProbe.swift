/// One side's clock reading, to align the two Macs' clocks for latency figures.
public struct ClockProbe: WireMessage {
  static let kind: UInt8 = 12

  /// Tells this probe's reply apart.
  public var id: UInt32
  /// When it was sent, on the sender's clock.
  public var sent: UInt64

  /// Creates a probe.
  ///
  /// - Parameters:
  ///   - id: Tells its reply apart.
  ///   - sent: When it was sent, in nanoseconds of the sender's host time.
  public init(id: UInt32, sent: UInt64) {
    self.id = id
    self.sent = sent
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    sent = try reader.u64()
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.u64(sent)
  }
}
