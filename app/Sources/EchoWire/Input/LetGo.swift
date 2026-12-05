/// Everything held on the shared Mac goes up: the window showing it stopped being key, or the viewer is leaving.
public struct LetGo: WireMessage {
  static let kind: UInt8 = 6

  /// Creates the message.
  public init() {}

  init(from reader: inout ByteReader) throws(WireError) {}

  func write(to writer: inout ByteWriter) {}
}
