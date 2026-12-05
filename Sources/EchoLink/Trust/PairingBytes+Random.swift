import EchoWire

extension PairingBytes {
  /// 32 fresh random bytes, for one pairing.
  static func random() -> PairingBytes {
    var generator = SystemRandomNumberGenerator()
    return PairingBytes(InlineArray { _ in UInt8.random(in: .min ... .max, using: &generator) })
  }
}
