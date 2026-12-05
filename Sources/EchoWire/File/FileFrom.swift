/// The sender's answer to where the receiver stands: the bytes of the item it held go on from the offset it held, or
/// from 0 when the sender couldn't prove the bytes held are its file's. Then that item's entry, or `done` when every
/// item came whole.
public struct FileFrom: WireMessage {
  static let kind: UInt8 = 15

  /// Where the item's bytes go on from: the offset held, or 0.
  public let offset: UInt64

  /// Creates where the sender goes on from.
  ///
  /// - Parameter offset: Where the item's bytes go on from.
  public init(offset: UInt64) {
    self.offset = offset
  }

  init(from reader: inout ByteReader) throws(WireError) {
    offset = try reader.u64()
  }

  func write(to writer: inout ByteWriter) {
    writer.u64(offset)
  }
}
