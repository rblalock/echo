import Foundation
import Testing

@testable import EchoWire

struct FrameTests {
  private func frame(flags: FrameFlags = [], qp: UInt8 = 30, sets: [Data] = []) -> Frame? {
    Frame(
      id: 1,
      generation: 1,
      flags: flags,
      qp: qp,
      capturedAt: 0,
      encodedAt: 0,
      parameterSets: sets,
      units: Data([0])
    )
  }

  @Test("flags or a QP this version doesn't define can't be sent and are refused when read")
  func undefined() throws {
    #expect(frame(flags: FrameFlags(rawValue: 4)) == nil)
    #expect(frame(qp: 52) == nil)
    let made = try #require(frame())
    let bytes = made.encoded()
    var body = bytes.dropFirst(Framing.headerSize)
    body[body.startIndex + 8] = 4
    #expect(throws: WireError.unknownValue) {
      try Frame.decode(kind: Frame.kind, body: body)
    }
  }

  @Test("parameter sets that don't fit their fields can't be sent")
  func oversized() {
    #expect(frame(sets: Array(repeating: Data([1]), count: 256)) == nil)
    #expect(frame(sets: [Data(count: Int(UInt16.max) + 1)]) == nil)
  }

  @Test("another kind on the video lane is refused, not read as a frame")
  func otherKind() {
    #expect(throws: WireError.unknownKind(2)) {
      try Frame.decode(kind: 2, body: Data())
    }
  }
}
