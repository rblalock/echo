import Foundation

/// The next bytes of the block before: a slice of its packed bytes, never past the packed length it named.
public struct FilePacked: WireMessage {
  static let kind: UInt8 = 11

  /// The block's bytes.
  public let bytes: Data

  var capacity: Int {
    Framing.headerSize + bytes.count
  }

  /// A slice of a block; nil when it is empty or longer than ``FileData/longest``.
  ///
  /// - Parameter bytes: The block's bytes.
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
