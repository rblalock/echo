import Foundation

/// How messages sit on a lane: the body's length (32 bits), the kind (8 bits), then the body.
public enum Framing {
  /// The bytes before every body.
  public static let headerSize = 5

  /// Reads a header.
  ///
  /// - Parameters:
  ///   - header: The ``headerSize`` bytes before a body.
  ///   - lane: The lane it came on, which bounds the length.
  /// - Returns: The body's length and the message's kind.
  /// - Throws: ``WireError/tooLong(_:)`` when the length is over the lane's limit.
  public static func header(_ header: Data, on lane: Lane) throws(WireError) -> (length: Int, kind: UInt8) {
    var reader = ByteReader(header)
    let length = Int(try reader.u32())
    let kind = try reader.u8()
    try reader.finish()
    guard length <= lane.longest else {
      throw .tooLong(length)
    }
    return (length, kind)
  }

  /// The message with its header, written into one buffer of the size it asks for.
  static func encode(_ message: some WireMessage) -> Data {
    var writer = ByteWriter(capacity: message.capacity)
    writer.u32(0)
    writer.u8(type(of: message).kind)
    message.write(to: &writer)
    writer.setU32(UInt32(writer.data.count - headerSize), at: 0)
    return writer.data
  }

  /// A message of a kind that has no body: its header alone.
  static func encode(kind: UInt8) -> Data {
    var writer = ByteWriter(capacity: headerSize)
    writer.u32(0)
    writer.u8(kind)
    return writer.data
  }

  /// Checks that the body of a message with no fields is empty.
  static func decodeEmpty(_ body: Data) throws(WireError) {
    let reader = ByteReader(body)
    try reader.finish()
  }

  /// A body read as exactly one message.
  static func decode<Message: WireMessage>(_ type: Message.Type, from body: Data) throws(WireError) -> Message {
    var reader = ByteReader(body)
    let message = try Message(from: &reader)
    try reader.finish()
    return message
  }
}
