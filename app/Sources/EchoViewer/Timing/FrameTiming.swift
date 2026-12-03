/// Where one frame's time went, from the shared Mac's screen to this one's, every time on this Mac's clock.
struct FrameTiming: Equatable {
  /// When it reached the screen here.
  let presentedAt: UInt64
  /// Its size on the wire.
  let bytes: Int
  /// The quantizer it was encoded at.
  let qp: UInt8
  /// Whether it was a sharpening step.
  let sharpening: Bool
  /// Capture to encoded, on the shared Mac.
  let encode: Duration
  /// Encoded there to received here: sending and the network.
  let network: Duration
  /// Received to decoded.
  let decode: Duration
  /// Decoded to on screen.
  let present: Duration
  /// The shared Mac's screen showing it to this one showing it.
  let glass: Duration

  /// Lines a frame's times up.
  ///
  /// - Parameters:
  ///   - frame: The frame's own times and size.
  ///   - decoded: When it was decoded here.
  ///   - presented: When it reached the screen here.
  ///   - offset: How far the shared Mac's clock is ahead of this one's.
  init(_ frame: FrameRecord, decoded: UInt64, presented: UInt64, offset: Int64) {
    let captured = Int64(bitPattern: frame.capturedAt) &- offset
    let encoded = Int64(bitPattern: frame.encodedAt) &- offset
    presentedAt = presented
    bytes = frame.bytes
    qp = frame.qp
    sharpening = frame.sharpening
    encode = Self.span(Int64(bitPattern: frame.capturedAt), Int64(bitPattern: frame.encodedAt))
    network = Self.span(encoded, Int64(bitPattern: frame.received))
    decode = Self.span(Int64(bitPattern: frame.received), Int64(bitPattern: decoded))
    present = Self.span(Int64(bitPattern: decoded), Int64(bitPattern: presented))
    glass = Self.span(captured, Int64(bitPattern: presented))
  }

  // A stage the clocks' small error makes negative counts as none.
  private static func span(_ from: Int64, _ to: Int64) -> Duration {
    .nanoseconds(max(0, to &- from))
  }
}
