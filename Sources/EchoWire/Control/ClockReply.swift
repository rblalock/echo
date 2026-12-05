/// The answer to a ``ClockProbe``: its send time back, and when the other side received it and replied.
public struct ClockReply: WireMessage {
  static let kind: UInt8 = 13

  /// The probe's ID.
  public var id: UInt32
  /// When the probe was sent, on the prober's clock.
  public var sent: UInt64
  /// When it arrived, on the replier's clock.
  public var received: UInt64
  /// When this reply left, on the replier's clock.
  public var replied: UInt64

  /// Creates a reply; every time is in nanoseconds of host time.
  ///
  /// - Parameters:
  ///   - id: The probe's ID.
  ///   - sent: When the probe was sent, on the prober's clock.
  ///   - received: When it arrived, on the replier's clock.
  ///   - replied: When this reply left, on the replier's clock.
  public init(id: UInt32, sent: UInt64, received: UInt64, replied: UInt64) {
    self.id = id
    self.sent = sent
    self.received = received
    self.replied = replied
  }

  /// The answer to a probe, as either Mac makes it the moment the probe arrives.
  ///
  /// - Parameters:
  ///   - probe: The probe.
  ///   - received: When it arrived, on this Mac's clock.
  ///   - replied: When this reply leaves, on this Mac's clock.
  public init(answering probe: ClockProbe, received: UInt64, replied: UInt64) {
    self.init(id: probe.id, sent: probe.sent, received: received, replied: replied)
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    sent = try reader.u64()
    received = try reader.u64()
    replied = try reader.u64()
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.u64(sent)
    writer.u64(received)
    writer.u64(replied)
  }
}
