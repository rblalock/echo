import Foundation
import Testing

@testable import EchoWire

struct FramingTests {
  @Test("a length longer than its lane allows is refused before any body is read")
  func tooLong() {
    var header = ByteWriter(capacity: Framing.headerSize)
    header.u32(UInt32(Lane.input.longest + 1))
    header.u8(FrameAck.kind)
    #expect(throws: WireError.tooLong(Lane.input.longest + 1)) {
      try Framing.header(header.data, on: .input)
    }
  }

  @Test("a stream whose first byte names no lane is refused")
  func unknownLane() {
    #expect(throws: WireError.unknownLane(9)) {
      try Lane(byte: 9)
    }
  }
}
