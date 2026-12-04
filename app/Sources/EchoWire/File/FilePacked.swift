import Foundation

/// The next bytes of the packed file whose entry came before: a slice of the one LZFSE stream its bytes were packed
/// into, which unpacks to exactly the file's size. A file's bytes come either all as data or all as packed slices.
public struct FilePacked: WireMessage {
  static let kind: UInt8 = 11

  /// The bytes of the stream.
  public let bytes: Data

  var capacity: Int {
    Framing.headerSize + bytes.count
  }

  /// A slice of a packed file; nil when it is empty or longer than ``FileData/longest``.
  ///
  /// - Parameter bytes: The bytes of the stream.
  public init?(_ bytes: Data) {
    guard Self.isAllowed(bytes.count) else {
      return nil
    }
    self.bytes = bytes
  }

  init(from reader: inout ByteReader) throws(WireError) {
    bytes = reader.rest()
    guard Self.isAllowed(bytes.count) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.bytes(bytes)
  }

  private static func isAllowed(_ count: Int) -> Bool {
    count > 0 && count <= FileData.longest
  }
}
