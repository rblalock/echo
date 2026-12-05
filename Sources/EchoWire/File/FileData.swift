import Foundation

/// The next bytes of the file whose entry came before.
public struct FileData: WireMessage {
  static let kind: UInt8 = 5
  /// The most bytes one piece carries: the largest piece the side pace hands over, well inside the transfer's credit.
  public static let longest = 64 * 1024

  /// The bytes.
  public let bytes: Data

  var capacity: Int {
    Framing.headerSize + bytes.count
  }

  /// A piece of a file; nil when it is empty or longer than ``longest``.
  ///
  /// - Parameter bytes: The bytes.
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
    count > 0 && count <= longest
  }
}
