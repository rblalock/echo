import Foundation

extension FileBlock {
  /// The bytes a block holds: messages as they go on the lane, one after another.
  ///
  /// - Parameter messages: The entries and data.
  /// - Returns: Their bytes.
  public static func bytes(of messages: [FileMessage]) -> Data {
    var bytes = Data()
    for message in messages {
      bytes.append(message.encoded())
    }
    return bytes
  }

  /// The messages a block's bytes hold: whole entries and data, one after another, and nothing after them.
  ///
  /// - Parameter bytes: The block, unpacked.
  /// - Returns: The messages, in order.
  /// - Throws: ``WireError`` when a message is cut short, is garbled or is of another kind, or a byte is left over.
  public static func messages(in bytes: Data) throws(WireError) -> [FileMessage] {
    var messages: [FileMessage] = []
    var at = bytes.startIndex
    while at < bytes.endIndex {
      guard bytes.endIndex - at >= Framing.headerSize else {
        throw .truncated
      }
      let (length, kind) = try Framing.header(bytes[at..<at + Framing.headerSize], on: .file)
      guard kind == FileEntry.kind || kind == FileData.kind else {
        throw .unknownKind(kind)
      }
      let start = at + Framing.headerSize
      guard bytes.endIndex - start >= length else {
        throw .truncated
      }
      messages.append(try FileMessage.decode(kind: kind, body: bytes[start..<start + length]))
      at = start + length
    }
    return messages
  }
}
