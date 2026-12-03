import Foundation

/// Exactly 32 bytes in pairing: a random value, or the SHA-256 that commits to one.
public struct PairingBytes: Equatable, Sendable {
  static let size = 32

  /// The bytes.
  public let data: Data

  /// Wraps exactly 32 bytes, such as a SHA-256 digest.
  ///
  /// - Parameter bytes: The bytes.
  public init(_ bytes: InlineArray<32, UInt8>) {
    data = Data(bytes.indices.map { bytes[$0] })
  }

  /// 32 fresh random bytes, for one pairing.
  public static func random() -> PairingBytes {
    var generator = SystemRandomNumberGenerator()
    return PairingBytes(InlineArray { _ in UInt8.random(in: .min ... .max, using: &generator) })
  }

  init(from reader: inout ByteReader) throws(WireError) {
    data = try reader.bytes(Self.size)
  }

  func write(to writer: inout ByteWriter) {
    writer.bytes(data)
  }
}
