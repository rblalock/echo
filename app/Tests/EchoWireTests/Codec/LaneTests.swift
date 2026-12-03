import Testing

@testable import EchoWire

struct LaneTests {
  @Test("a stream whose first byte names no lane is refused")
  func unknownLane() {
    #expect(throws: WireError.unknownLane(9)) {
      try Lane(byte: 9)
    }
  }
}
