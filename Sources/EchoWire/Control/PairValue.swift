/// The shared Mac's random pairing value, sent once it holds the viewer's commitment.
public struct PairValue: WireMessage {
  static let kind: UInt8 = 4

  /// The shared Mac's random value.
  public var value: PairingBytes

  /// Creates the shared Mac's value.
  ///
  /// - Parameter value: Its random value.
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
