/// Why bytes from the other Mac couldn't be read as a message.
public enum WireError: Error, Equatable, Sendable {
  /// The message ended before one of its fields.
  case truncated
  /// The message had bytes after its last field.
  case leftover(Int)
  /// The message's kind isn't one this lane carries.
  case unknownKind(UInt8)
  /// The stream named a lane that doesn't exist.
  case unknownLane(UInt8)
  /// The message is longer than its lane allows.
  case tooLong(Int)
  /// A text field isn't UTF-8, or holds control or direction characters.
  case notText
  /// The other side isn't Echo.
  case notEcho
  /// The other side speaks another version of this wire.
  case otherVersion(UInt16)
  /// A field holds a value this version doesn't define.
  case unknownValue
}
