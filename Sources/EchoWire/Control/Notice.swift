/// A change on the shared Mac the viewer shows.
public enum Notice: UInt8, WireMessage {
  /// The shared Mac locked; the picture stops until it is unlocked there.
  case locked = 1
  /// The shared Mac was unlocked.
  case unlocked = 2
  /// Screen Recording is off for Echo on the shared Mac.
  case screenRecordingOff = 3
  /// Accessibility is off for Echo on the shared Mac, so it can only be watched.
  case accessibilityOff = 4
  /// The session ended from the shared Mac: Stop, Forget, sharing turned off, a newer session, or Echo quitting or
  /// reopening there. The viewer ends its visit rather than connecting again.
  case ended = 5
  /// The shared Mac couldn't start or keep its picture, for a reason other than Screen Recording.
  case pictureFailed = 6
  /// The person at the shared Mac let this viewer watch, not control.
  case watchOnly = 7
  /// This viewer may control the shared Mac again, after Accessibility was turned on there.
  case controlBack = 8
  /// Text was copied on the shared Mac, but macOS there would ask before Echo reads it, and nobody is there to
  /// answer: copying from it needs Echo set to Allow in Paste from Other Apps there.
  case clipboardNotAllowed = 9
  /// Files were copied on the shared Mac, but Echo there couldn't read them all, or they were more than a transfer
  /// carries, so they aren't offered.
  case filesUnreadable = 10

  static let kind: UInt8 = 11

  init(from reader: inout ByteReader) throws(WireError) {
    guard let notice = Notice(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    self = notice
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(rawValue)
  }
}
