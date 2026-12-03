/// What a picture is encoded as: which frame it becomes, and how.
struct EncodeRequest: Sendable {
  /// The frame's ID.
  let id: UInt32
  /// The stream it belongs to.
  let generation: UInt32
  /// When the screen showed it.
  let capturedAt: UInt64
  /// The quantizer, 0 to 51; lower is finer.
  let qp: UInt8
  /// Whether it must decode alone.
  let key: Bool
  /// Whether it is the same picture again, finer.
  let sharpening: Bool
}
