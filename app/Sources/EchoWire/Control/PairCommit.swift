/// The viewer's commitment to its pairing value, sent before the shared Mac shows its own value, so neither side
/// can steer the code the person compares.
public struct PairCommit: WireMessage {
  static let kind: UInt8 = 3

  /// The SHA-256 of the viewer's value.
  public var commitment: PairingBytes

  /// Creates a commitment.
  ///
  /// - Parameter commitment: The SHA-256 of the viewer's value.
  public init(commitment: PairingBytes) {
    self.commitment = commitment
  }

  init(from reader: inout ByteReader) throws(WireError) {
    commitment = try PairingBytes(from: &reader)
  }

  func write(to writer: inout ByteWriter) {
    commitment.write(to: &writer)
  }
}
