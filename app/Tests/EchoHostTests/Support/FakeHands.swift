import CoreGraphics
import EchoLink
import EchoWire
import Foundation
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
  /// The files each posted drop carried, in turn.
  let drops = Mutex<[[URL]]>([])
  /// Whether the place under a posted drop takes it.
  let takesDrops = Mutex(false)
  /// What each paste put on the clipboard, in turn.
  let pasted = Mutex<[Pasted]>([])
  /// Whether the clipboard takes what is pasted.
  let takesPastes = Mutex(true)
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
      point: { x, y in CGPoint(x: Double(x), y: Double(y)) },
      drop: { files, _ in
        self.drops.withLock { $0.append(files) }
        return self.takesDrops.withLock { $0 }
      },
      copied: { self.copies.withLock { $0.isEmpty ? nil : $0.removeFirst() } },
      copy: { pasted in
        self.pasted.withLock { $0.append(pasted) }
        return self.takesPastes.withLock { $0 }
      },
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
