/// The viewer's first message: it is Echo, of this version, and its Mac's name.
public struct Hello: WireMessage {
  static let kind: UInt8 = 1

  /// The viewer Mac's name, as people call it.
  public var name: String

  /// Creates a hello.
  ///
  /// - Parameter name: The viewer Mac's name.
  public init(name: String) {
    self.name = name
  }

  init(from reader: inout ByteReader) throws(WireError) {
    try WireVersion.check(&reader)
    name = try reader.text()
  }

  func write(to writer: inout ByteWriter) {
    WireVersion.write(to: &writer)
    writer.text(name)
  }
}
