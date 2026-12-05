/// Where the receiver stands in a transfer the link cut, as a resume is answered: every item before ``item`` came
/// whole, and ``offset`` bytes of that item were written, whose SHA-256 is ``digest``.
public struct FileHeld: WireMessage {
  static let kind: UInt8 = 14

  /// The first item that isn't whole, counted from 0 in the order items go; the item count when every one is.
  public let item: UInt32
  /// The bytes written of that item: fewer than its size for a file, else 0.
  public let offset: UInt64
  /// The SHA-256 of those bytes: of no bytes when the offset is 0.
  public let digest: FileDigest

  /// Creates where the receiver stands.
  ///
  /// - Parameters:
  ///   - item: The first item that isn't whole; the item count when every one is.
  ///   - offset: The bytes written of it.
  ///   - digest: Their SHA-256.
  public init(item: UInt32, offset: UInt64, digest: FileDigest) {
    self.item = item
    self.offset = offset
    self.digest = digest
  }

  init(from reader: inout ByteReader) throws(WireError) {
    item = try reader.u32()
    offset = try reader.u64()
    digest = try FileDigest(from: &reader)
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(item)
    writer.u64(offset)
    digest.write(to: &writer)
  }
}
