import Synchronization
import Testing

@testable import EchoLink

struct SideHoldTests {
  private final class Stream: Sendable {}

  @Test("a side stream is let go while its connection is alive, and kept for good once it has ended")
  func letGoOrKept() async {
    let connected = Atomic(true)
    weak var alive: Stream?
    weak var ended: Stream?
    do {
      let stream = Stream()
      alive = stream
      let hold = SideHold(stream) { connected.load(ordering: .relaxed) }
      hold.release()
      let lent = await hold.lending { _ in true }
      #expect(lent == nil)
    }
    #expect(alive == nil)
    let before = EndedConnections.count
    do {
      let stream = Stream()
      ended = stream
      let hold = SideHold(stream) { connected.load(ordering: .relaxed) }
      connected.store(false, ordering: .relaxed)
      hold.release()
    }
    #expect(ended != nil)
    #expect(EndedConnections.count > before)
  }

  @Test("a side stream whose last copy goes without being ended is decided the same way, and its waiter hears it")
  func lastCopy() async {
    weak var gone: Stream?
    let released: Ending
    do {
      let stream = Stream()
      gone = stream
      let hold = SideHold(stream) { true }
      released = hold.released
    }
    await released.wait()
    #expect(gone == nil)
  }

  @Test("a release while a send still runs waits for it, and the connection as the send ends decides")
  func sendRunning() async {
    let connected = Atomic(true)
    weak var kept: Stream?
    let (lent, lend) = AsyncStream<Void>.makeStream()
    let (going, go) = AsyncStream<Void>.makeStream()
    let hold: SideHold<Stream>
    do {
      let stream = Stream()
      kept = stream
      hold = SideHold(stream) { connected.load(ordering: .relaxed) }
    }
    let sending = Task {
      await hold.lending { _ in
        lend.yield()
        for await _ in going {
          return
        }
      }
    }
    for await _ in lent {
      break
    }
    hold.release()
    #expect(!hold.released.hasEnded)
    connected.store(false, ordering: .relaxed)
    go.yield()
    await sending.value
    #expect(hold.released.hasEnded)
    #expect(kept != nil)
    let after = await hold.lending { _ in true }
    #expect(after == nil)
  }
}
