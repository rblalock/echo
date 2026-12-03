import Foundation

/// One picture as the encoder made it, ready to become a ``Frame``.
struct EncodedFrame: Sendable {
  /// Its ID, which the viewer's acknowledgement names.
  let id: UInt32
  /// The stream it belongs to.
  let generation: UInt32
  /// The quantizer it was encoded at.
  let qp: UInt8
  /// Whether it decodes alone.
  let isKey: Bool
  /// Whether it is the same picture again, finer.
  let isSharpening: Bool
  /// VPS, SPS and PPS, on key frames only.
  let parameterSets: [Data]
  /// The access unit: NAL units, each after its 4-byte length.
  let units: Data

  /// Its size on the wire, near enough to pace by.
  var bytes: Int {
    units.count + parameterSets.reduce(0) { $0 + $1.count }
  }
  /// When the screen showed it, in host time nanoseconds.
  let capturedAt: UInt64
  /// When the encoder finished it.
  let encodedAt: UInt64
}
