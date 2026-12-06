import EchoTestSupport
import Synchronization
import Testing

@testable import EchoLink

struct DeadlineTests {
  @Test("work that never stops, even when cancelled, still fails at the limit")
  func limit() async {
    let clock = ManualClock()
    // The work's wait, kept so it can end after the check: work that never stops, until the test lets it.
    let held = Mutex<CheckedContinuation<Void, Never>?>(nil)
    async let result = Result { () async throws(LinkError) -> Int in
      try await withDeadline(
        .seconds(2),
        failure: .unreachable("work"),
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
    #expect(throws: LinkError.unreachable("work")) { try outcome.get() }
    await eventually { held.withLock { $0 != nil } }
    held.withLock { $0?.resume() }
  }

  @Test("cancelled, work that never stops fails at once as closed")
  func cancelled() async {
    // The work's wait, kept so it can end after the check: work that never stops, until the test lets it.
    let held = Mutex<CheckedContinuation<Void, Never>?>(nil)
    let dialling = Task { () -> Result<Int, LinkError> in
      await Result { () async throws(LinkError) -> Int in
        try await withDeadline(.seconds(5), failure: .unreachable("work"), pause: ManualClock.never) {
          () async throws(LinkError) in
          await withCheckedContinuation { wait in held.withLock { $0 = wait } }
          return 1
        }
      }
    }
    await eventually { held.withLock { $0 != nil } }
    dialling.cancel()
    let outcome = await dialling.value
    #expect(throws: LinkError.closed) { try outcome.get() }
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
      try await withDeadline(.seconds(5), failure: .unreachable("work"), endingOn: early, pause: ManualClock.never) {
        () async throws(LinkError) -> Int in
        try? await ManualClock.never(.seconds(60))
        return 1
      }
    }
    end.yield(.otherKey("work"))
    let outcome = await result
    #expect(throws: LinkError.otherKey("work")) { try outcome.get() }
  }
}
