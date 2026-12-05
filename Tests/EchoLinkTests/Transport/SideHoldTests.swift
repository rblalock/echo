import Synchronization
import Testing

@testable import EchoLink

struct SideHoldTests {
  private final class Stream: Sendable {}

  @Test("a side stream the viewer opened is kept from the moment it arrives, and its end grants one stream more, once")
  func accepted() async {
    let grants = Atomic(0)
    weak var kept: Stream?
    let before = EndedConnections.count
    do {
      let stream = Stream()
      kept = stream
      let hold = SideHold.accepted(stream) { grants.add(1, ordering: .relaxed) }
      // Kept before anything runs on it, so a read cut short or a hold dropped can never let it go.
      #expect(EndedConnections.count > before)
      #expect(grants.load(ordering: .relaxed) == 0)
      hold.release()
      hold.release()
    }
    #expect(kept != nil)
    #expect(grants.load(ordering: .relaxed) == 1)
  }

  @Test("a side stream this Mac opened is let go while it and its connection are up, and kept for good otherwise")
  func opened() {
    let connected = Atomic(true)
    weak var alive: Stream?
    weak var ended: Stream?
    do {
      let stream = Stream()
      alive = stream
      SideHold.opened(stream) { _ in connected.load(ordering: .relaxed) }
        .release()
    }
    #expect(alive == nil)
    let before = EndedConnections.count
    do {
      let stream = Stream()
      ended = stream
      let hold = SideHold.opened(stream) { _ in connected.load(ordering: .relaxed) }
      connected.store(false, ordering: .relaxed)
      hold.release()
    }
    #expect(ended != nil)
    #expect(EndedConnections.count > before)
  }

  @Test("a side stream whose last copy goes without being ended is settled the same way, and its waiter hears it")
  func lastCopy() async {
    weak var gone: Stream?
    let released: Ending
    do {
      let stream = Stream()
      gone = stream
      let hold = SideHold.opened(stream) { _ in true }
      released = hold.released
    }
    await released.wait()
    #expect(gone == nil)
  }

  @Test("a release while a send still runs waits for it, and the stream as the send ends decides")
  func sendRunning() async {
    let connected = Atomic(true)
    weak var kept: Stream?
    let (lent, lend) = AsyncStream<Void>.makeStream()
    let (going, go) = AsyncStream<Void>.makeStream()
    let hold: SideHold<Stream>
    do {
      let stream = Stream()
      kept = stream
      hold = SideHold.opened(stream) { _ in connected.load(ordering: .relaxed) }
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
