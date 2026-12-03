import EchoLink
import EchoWire
import Synchronization

@testable import EchoHost

/// Input that is recorded instead of posted, and a lock the test turns.
final class FakeHands: Sendable {
  let posted = Mutex<[InputMessage]>([])
  let shown = Mutex<[UInt32]>([])
  let finished = Mutex(false)
  let allowed: Mutex<Bool>
  /// What each look at the clipboard finds, in turn; nothing once used up.
  let copies = Mutex<[ClipboardCopy?]>([])
  private let report: AsyncStream<Bool>.Continuation
  private let locks: AsyncStream<Bool>

  init(allowed: Bool = true) {
    self.allowed = Mutex(allowed)
    (locks, report) = AsyncStream.makeStream()
  }

  var posting: Posting {
    Posting(
      post: { message in self.posted.withLock { $0.append(message) } },
      show: { display in self.shown.withLock { $0.append(display) } },
      mayControl: { self.allowed.withLock { $0 } },
      copied: { self.copies.withLock { $0.isEmpty ? nil : $0.removeFirst() } },
      locks: locks,
      finish: {
        self.finished.withLock { $0 = true }
        self.report.finish()
      }
    )
  }

  func lock(_ locked: Bool) {
    report.yield(locked)
  }
}
