import Synchronization
import Testing

@testable import EchoHost

struct HiddenWindowsTests {
  @Test(
    "a window showing another Mac is left out while open, and a watcher hears each real change, until it stops watching"
  )
  func changes() {
    let hidden = HiddenWindows()
    let heard = Mutex(0)
    let token = hidden.watch { heard.withLock { $0 += 1 } }
    hidden.hide(42)
    hidden.hide(42)
    #expect(hidden.numbers == [42])
    hidden.unhide(42)
    #expect(hidden.numbers.isEmpty)
    hidden.unwatch(token)
    hidden.hide(7)
    #expect(heard.withLock { $0 } == 2)
  }
}
