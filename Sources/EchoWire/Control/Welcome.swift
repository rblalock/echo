/// The shared Mac's answer to a hello: it is Echo, of this version, its name, and whether it knows the viewer.
public struct Welcome: WireMessage {
  static let kind: UInt8 = 2

  /// The shared Mac's name, as people call it.
  public var name: String
  /// Whether the two Macs are paired; if not, pairing comes next.
  public var paired: Bool

  /// Creates a welcome.
  ///
  /// - Parameters:
  ///   - name: The shared Mac's name.
  ///   - paired: Whether the two Macs are paired.
  public init(name: String, paired: Bool) {
    self.name = name
    self.paired = paired
  }

  init(from reader: inout ByteReader) throws(WireError) {
    try WireVersion.check(&reader)
    name = try reader.text()
    paired = try reader.flag()
  }

  func write(to writer: inout ByteWriter) {
    WireVersion.write(to: &writer)
    writer.text(name)
    writer.flag(paired)
  }
}
