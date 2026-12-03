import EchoTestSupport
import Synchronization
import Testing

@testable import EchoLink

struct DeadlineTests {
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

  @Test("work that never stops, even when cancelled, still fails at the limit")
  func limit() async {
    let clock = ManualClock()
    // The work's wait, kept so it can end after the check: work that never stops, until the test lets it.
    let held = Mutex<CheckedContinuation<Void, Never>?>(nil)
    async let result = Result { () async throws(LinkError) -> Int in
      try await withDeadline(
        .seconds(2),
        failure: .unreachable("isswork"),
        pause: { try await clock.sleep(for: $0) }
      ) { () async throws(LinkError) in
        // Ignores cancellation, as a dial to a Mac that never answers may.
        await withCheckedContinuation { wait in held.withLock { $0 = wait } }
        return 1
      }
    }
    await eventually { clock.sleeping > 0 }
    clock.advance(by: .seconds(2))
    let outcome = await result
    #expect(throws: LinkError.unreachable("isswork")) { try outcome.get() }
    await eventually { held.withLock { $0 != nil } }
    held.withLock { $0?.resume() }
  }

  @Test("work done in time returns its value")
  func inTime() async throws {
    let value = try await withDeadline(.seconds(5), failure: .closed, pause: ManualClock.never) {
      () async throws(LinkError) in 7
    }
    #expect(value == 7)
  }

  @Test("an early ending fails the work at once with its own error, before the time runs out")
  func endedEarly() async {
    let (early, end) = AsyncStream<LinkError>.makeStream()
    async let result = Result { () async throws(LinkError) -> Int in
      try await withDeadline(.seconds(5), failure: .unreachable("isswork"), endingOn: early, pause: ManualClock.never) {
        () async throws(LinkError) -> Int in
        try? await ManualClock.never(.seconds(60))
        return 1
      }
    }
    end.yield(.otherKey("isswork"))
    let outcome = await result
    #expect(throws: LinkError.otherKey("isswork")) { try outcome.get() }
  }
}
