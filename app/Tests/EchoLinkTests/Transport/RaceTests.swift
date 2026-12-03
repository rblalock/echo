import Synchronization
import Testing

@testable import EchoLink

struct RaceTests {
  @Test("the first outcome wins, later ones are ignored, and the losers are stopped once")
  func race() async {
    let race = Race<Int>()
    let stops = Mutex(0)
    race.onSettle { stops.withLock { $0 += 1 } }
    race.settle(1)
    race.settle(2)
    race.onSettle { stops.withLock { $0 += 1 } }
    let first = await withCheckedContinuation { race.wait($0) }
    #expect(first == 1)
    #expect(stops.withLock { $0 } == 2)
  }
}
