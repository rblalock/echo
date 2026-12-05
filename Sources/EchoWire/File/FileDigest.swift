import Foundation

/// The SHA-256 of the bytes a receiver holds of a file cut short, which the sender checks its own file's first bytes
/// against before going on after them.
public struct FileDigest: Equatable, Sendable {
  static let size = 32

  /// The 32 bytes.
  public let data: Data

  /// Wraps a SHA-256 digest.
  ///
  /// - Parameter bytes: The digest.
  public init(_ bytes: InlineArray<32, UInt8>) {
    data = Data(bytes.indices.map { bytes[$0] })
  }

  init(from reader: inout ByteReader) throws(WireError) {
    data = try reader.bytes(Self.size)
  }

  func write(to writer: inout ByteWriter) {
    writer.bytes(data)
  }
}
