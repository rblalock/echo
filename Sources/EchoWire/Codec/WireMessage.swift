/// A message with a fixed layout: its kind, unique on its lane, and its fields in order.
protocol WireMessage: Sendable, Equatable {
  static var kind: UInt8 { get }
  /// The bytes to reserve when writing, so a large message is written into one buffer.
  var capacity: Int { get }

  init(from reader: inout ByteReader) throws(WireError)
  func write(to writer: inout ByteWriter)
}

extension WireMessage {
  var capacity: Int {
    64
  }
}
