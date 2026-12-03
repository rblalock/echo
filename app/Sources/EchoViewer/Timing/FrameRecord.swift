import EchoWire

/// What the viewer keeps of a frame once its picture is handed on: its times on the shared Mac, its size, and whether
/// it was a sharpening step, which shows an old picture finer and so says nothing about how fast new ones arrive.
struct FrameRecord: Equatable, Sendable {
  let capturedAt: UInt64
  let encodedAt: UInt64
  let received: UInt64
  let qp: UInt8
  let bytes: Int
  let sharpening: Bool

  init(_ frame: Frame, received: UInt64) {
    capturedAt = frame.capturedAt
    encodedAt = frame.encodedAt
    self.received = received
    qp = frame.qp
    bytes = frame.units.count + frame.parameterSets.reduce(0) { $0 + $1.count }
    sharpening = frame.flags.contains(.sharpening)
  }
}
