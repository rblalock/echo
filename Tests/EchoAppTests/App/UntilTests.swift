import EchoTestSupport
import Observation
import Testing

@testable import EchoApp

@MainActor
struct UntilTests {
  @Observable
  final class Flag {
    var on = false
    @ObservationIgnored var reads = 0
  }

  @Test("a wait reads its condition again only when what it read changes, and returns once it holds")
  func readsOnChange() async {
    let flag = Flag()
    let waiting = Task {
      await until {
        flag.reads += 1
        return flag.on
      }
    }
    await eventually { flag.reads == 1 }
    for _ in 0..<10 {
      await Task.yield()
    }
    #expect(flag.reads == 1)
    flag.on = true
    await waiting.value
    #expect(flag.reads == 2)
  }

  @Test("a wait whose condition never holds ends when its task is cancelled")
  func endsWhenCancelled() async {
    let waiting = Task { await until { false } }
    waiting.cancel()
    await waiting.value
  }
}
