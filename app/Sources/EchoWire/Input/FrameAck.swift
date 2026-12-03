/// The viewer has a frame: sent the moment it arrives, so the shared Mac's pacing never waits on decoding. Decoded
/// and presented are reserved, always zero: the viewer measures those stages itself.
public struct FrameAck: WireMessage {
  static let kind: UInt8 = 1

  /// The frame's ID.
  public var id: UInt32
  /// When its last byte arrived, in nanoseconds of the viewer's host time.
  public var received: UInt64

  /// Creates an acknowledgement.
  ///
  /// - Parameters:
  ///   - id: The frame's ID.
  ///   - received: When its last byte arrived.
  public init(id: UInt32, received: UInt64) {
    self.id = id
    self.received = received
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    received = try reader.u64()
    // Two reserved times, always zero; anything else is a value this version doesn't know.
    guard try reader.u64() == 0, try reader.u64() == 0 else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.u64(received)
    writer.u64(0)
    writer.u64(0)
  }
}
