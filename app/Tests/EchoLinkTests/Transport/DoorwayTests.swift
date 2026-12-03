import EchoTestSupport
import Testing

@testable import EchoLink

struct DoorwayTests {
  @Test("past its room, the connection that has waited longest is turned away, never one already let in")
  func oldestTurnedAway() {
    let doorway = Doorway(room: 2)
    let turned = Recorder<Int>()
    let first = doorway.enter { turned.record(1) }
    _ = doorway.enter { turned.record(2) }
    doorway.leave(first)
    _ = doorway.enter { turned.record(3) }
    #expect(turned.all.isEmpty)
    _ = doorway.enter { turned.record(4) }
    #expect(turned.all == [2])
    _ = doorway.enter { turned.record(5) }
    #expect(turned.all == [2, 3])
  }
}
