/// A packed block, from the sender: entries and data as they would have gone on the lane, one after another, packed
/// with one method. Its packed bytes follow, in ``FilePacked`` slices, exactly ``packed`` of them and nothing between.
public struct FileBlock: WireMessage {
  static let kind: UInt8 = 12
  /// The most bytes a block unpacks to: sixteen data messages of the largest size, headers included, so a large
  /// file's blocks are whole data messages. LZMA saved 19.2% of a video in blocks of 1 MiB against 15.6% in 512 KiB,
  /// and its encoder held 28 MiB for one, against 62 MiB for 4 MiB.
  public static let longest = 16 * (Framing.headerSize + FileData.longest)
  /// The fewest bytes a block unpacks to: one data message of one byte.
  public static let shortest = Framing.headerSize + 1

  /// How it was packed.
  public let method: FileMethod
  /// The bytes it unpacks to.
  public let unpacked: Int
  /// The bytes it was packed to, which follow it.
  public let packed: Int

  /// Creates a block; nil when it unpacks to fewer than ``shortest`` bytes or more than ``longest``, or was packed to
  /// none or to no fewer than it unpacks to.
  ///
  /// - Parameters:
  ///   - method: How it was packed.
  ///   - unpacked: The bytes it unpacks to.
  ///   - packed: The bytes it was packed to.
  public init?(method: FileMethod, unpacked: Int, packed: Int) {
    guard Self.isAllowed(unpacked: unpacked, packed: packed) else {
      return nil
    }
    self.method = method
    self.unpacked = unpacked
    self.packed = packed
  }

  init(from reader: inout ByteReader) throws(WireError) {
    guard let method = FileMethod(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    let unpacked = Int(try reader.u32())
    let packed = Int(try reader.u32())
    guard Self.isAllowed(unpacked: unpacked, packed: packed) else {
      throw .unknownValue
    }
    self.method = method
    self.unpacked = unpacked
    self.packed = packed
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(method.rawValue)
    writer.u32(UInt32(unpacked))
    writer.u32(UInt32(packed))
  }

  private static func isAllowed(unpacked: Int, packed: Int) -> Bool {
    unpacked >= shortest && unpacked <= longest && packed > 0 && packed < unpacked
  }
}
