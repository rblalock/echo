/// The pointer left the picture with the primary button held, carrying a press that began on it: the shared Mac offers
/// the files its own drag names, if a drag of files began under that press.
public struct DraggedOut: WireMessage {
  static let kind: UInt8 = 7

  /// Creates the message.
  public init() {}

  init(from reader: inout ByteReader) throws(WireError) {}

  func write(to writer: inout ByteWriter) {}
}
