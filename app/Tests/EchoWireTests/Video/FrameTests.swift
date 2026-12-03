import Foundation
import Testing

@testable import EchoWire

struct FrameTests {
  private func frame(flags: FrameFlags = [], qp: UInt8 = 30, sets: [Data] = [], units: Data = Data([0])) -> Frame? {
    Frame(
      id: 1,
      generation: 1,
      flags: flags,
      qp: qp,
      capturedAt: 0,
      encodedAt: 0,
      parameterSets: sets,
      units: units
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
    #expect(frame(flags: .keyFrame, sets: Array(repeating: Data([1]), count: 255)) != nil)
    #expect(frame(flags: .keyFrame, sets: Array(repeating: Data([1]), count: 256)) == nil)
    #expect(frame(flags: .keyFrame, sets: [Data(count: Int(UInt16.max))]) != nil)
    #expect(frame(flags: .keyFrame, sets: [Data(count: Int(UInt16.max) + 1)]) == nil)
  }

  @Test("parameter sets come with key frames only: another frame can't be sent with them, and is refused when read")
  func setsOnKeyFramesOnly() throws {
    #expect(frame(sets: [Data([1])]) == nil)
    let key = try #require(frame(flags: .keyFrame, sets: [Data([1])]))
    var body = key.encoded()
      .dropFirst(Framing.headerSize)
    body[body.startIndex + 8] = 0
    #expect(throws: WireError.unknownValue) {
      try Frame.decode(kind: Frame.kind, body: body)
    }
  }

  @Test("a frame over the video lane's limit can't be made")
  func overLaneLimit() {
    #expect(frame(units: Data(count: Lane.video.longest + 1)) == nil)
  }

  @Test("another kind on the video lane is refused, not read as a frame")
  func otherKind() {
    #expect(throws: WireError.unknownKind(2)) {
      try Frame.decode(kind: 2, body: Data())
    }
  }
}
