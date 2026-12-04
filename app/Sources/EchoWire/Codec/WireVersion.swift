/// What the first message each way starts with, in every version: four bytes saying it is Echo, then the
/// version. Nothing after them is read unless the versions match.
public enum WireVersion {
  /// This build's version of the wire.
  public static let current: UInt16 = 3

  static let magic: [UInt8] = Array("ECHO".utf8)

  static func write(to writer: inout ByteWriter) {
    for byte in magic {
      writer.u8(byte)
    }
    writer.u16(current)
  }

  static func check(_ reader: inout ByteReader) throws(WireError) {
    for byte in magic {
      guard try reader.u8() == byte else {
        throw .notEcho
      }
    }
    let version = try reader.u16()
    guard version == current else {
      throw .otherVersion(version)
    }
  }
}
