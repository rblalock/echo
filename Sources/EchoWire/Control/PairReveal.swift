/// The viewer's pairing value, revealed once it has the shared Mac's; it must match the commitment.
public struct PairReveal: WireMessage {
  static let kind: UInt8 = 5

  /// The value the commitment was made from.
  public var value: PairingBytes

  /// Creates the reveal.
  ///
  /// - Parameter value: The viewer's random value.
  public init(value: PairingBytes) {
    self.value = value
  }

  init(from reader: inout ByteReader) throws(WireError) {
    value = try PairingBytes(from: &reader)
  }

  func write(to writer: inout ByteWriter) {
    value.write(to: &writer)
  }
}
