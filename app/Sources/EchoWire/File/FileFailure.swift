/// Why a transfer ended before it landed, from either Mac. Nothing of it is kept.
public enum FileFailure: UInt8, WireMessage {
  /// The person cancelled it.
  case cancelled = 1
  /// The sender couldn't read an item.
  case couldntRead = 2
  /// The receiver couldn't write an item.
  case couldntWrite = 3
  /// The receiver ran out of room.
  case noRoom = 4
  /// A message broke the transfer's rules: more than was offered, a path whose folder hasn't come, a second entry at
  /// one path, one under a link, data past a file's size or past the credit, or a block that doesn't unpack to exactly
  /// its length, or holds anything but whole entries and data.
  case badEntry = 5

  static let kind: UInt8 = 8

  init(from reader: inout ByteReader) throws(WireError) {
    guard let failure = FileFailure(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    self = failure
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(rawValue)
  }
}
