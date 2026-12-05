/// The viewer's first message of a transfer it asks for: the files the shared Mac offered under this number. The shared
/// Mac then sends them as a sender does, or refuses.
public struct FileFetch: WireMessage {
  static let kind: UInt8 = 9

  /// The number of the ``FilesOffered`` or ``DragOffered`` the shared Mac sent in this session.
  public let id: UInt32

  /// Creates a fetch; nil for number 0, which no offer has.
  ///
  /// - Parameter id: The offer's number.
  public init?(id: UInt32) {
    guard id > 0 else {
      return nil
    }
    self.id = id
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    guard id > 0 else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
  }
}
