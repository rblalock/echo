import Testing

@testable import EchoWire

struct LaneTests {
  @Test("a stream whose first byte names no lane is refused")
  func unknownLane() {
    #expect(throws: WireError.unknownLane(9)) {
      try Lane(byte: 9)
    }
  }

  @Test("the file lane is a side lane and the session's three are not, so three lanes make a link whatever follows")
  func sideLanes() {
    #expect(Lane.session.allSatisfy { !$0.isSide })
    #expect(Lane.file.isSide)
    #expect(Set(Lane.allCases) == Set(Lane.session + [.file]))
  }

  @Test("byte 4 names no lane yet, so a stream that starts with it ends alone")
  func reserved() {
    #expect(throws: WireError.unknownLane(4)) {
      try Lane(byte: 4)
    }
  }
}
