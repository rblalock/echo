/// Why the receiver won't take an offer, or the shared Mac won't serve a fetch. Nothing of it was sent.
public enum FileRefusal: UInt8, WireMessage {
  /// The viewer may only watch this Mac.
  case notAllowed = 1
  /// The receiving Mac is locked.
  case locked = 2
  /// The files don't fit in the room there.
  case noRoom = 3
  /// The receiving Mac can't use the folder they would go to.
  case cantUseFolder = 4
  /// More items than the receiver takes at once.
  case tooManyItems = 5
  /// What was fetched is no longer offered: a newer copy took its place, or it was fetched already.
  case gone = 6

  static let kind: UInt8 = 3

  init(from reader: inout ByteReader) throws(WireError) {
    guard let refusal = FileRefusal(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    self = refusal
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(rawValue)
  }
}
