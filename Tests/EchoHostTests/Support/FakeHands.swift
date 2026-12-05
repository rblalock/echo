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
  /// What each look at the clipboard finds, in turn; nothing once used up. Files or a picture wait for a look that
  /// takes them.
  let copies = Mutex<[ClipboardCopy?]>([])
  /// How many times the clipboard was looked at.
  let looks = Mutex(0)
  /// How many times files or a picture were handed back to go again.
  let handedBack = Mutex(0)
  /// The files each posted drop carried, in turn.
  let drops = Mutex<[[URL]]>([])
  /// Whether the place under a posted drop takes it.
  let takesDrops = Mutex(false)
  /// What each paste put on the clipboard, in turn.
  let pasted = Mutex<[ClipboardFiles]>([])
  /// Whether the clipboard takes what is pasted.
  let takesPastes = Mutex(true)
  /// What the drag pasteboard names now: a drag the test begins changes its count.
  let drag = Mutex(DragLook.Named(count: 0, files: [], promises: 0))
  /// How many times the drag pasteboard's count was read, as a press noted it.
  let dragCounts = Mutex(0)
  private let report: AsyncStream<Bool>.Continuation
  private let locks: AsyncStream<Bool>
  /// How many times letting go began.
  let finishing = Mutex(0)
  // Letting go waits until `letFinish()` while held, as a poster with orders still queued does.
  private let held: Mutex<(on: Bool, waiting: [CheckedContinuation<Void, Never>])>

  /// Hands that may post, or not, and whose letting go waits for ``letFinish()`` when `holdsFinish`.
  init(allowed: Bool = true, holdsFinish: Bool = false) {
    self.allowed = Mutex(allowed)
    held = Mutex((holdsFinish, []))
    (locks, report) = AsyncStream.makeStream()
  }

  /// Lets every letting go waiting, and any later, finish.
  func letFinish() {
    let waiting = held.withLock { held in
      held.on = false
      defer { held.waiting = [] }
      return held.waiting
    }
    for continuation in waiting {
      continuation.resume()
    }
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
      copied: { files in
        self.looks.withLock { $0 += 1 }
        return self.copies.withLock { copies in
          guard let first = copies.first else {
            return nil
          }
          switch first {
          case .files?, .picture?: return files ? copies.removeFirst() : nil
          default: return copies.removeFirst()
          }
        }
      },
      again: { self.handedBack.withLock { $0 += 1 } },
      copy: { pasted in
        self.pasted.withLock { $0.append(pasted) }
        return self.takesPastes.withLock { $0 }
      },
      drags: DragLook(
        count: {
          self.dragCounts.withLock { $0 += 1 }
          return self.drag.withLock { $0.count }
        },
        named: { self.drag.withLock { $0 } }
      ),
      locks: locks,
      finish: {
        self.finishing.withLock { $0 += 1 }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
          let goes = self.held.withLock { held in
            guard held.on else {
              return true
            }
            held.waiting.append(continuation)
            return false
          }
          if goes {
            continuation.resume()
          }
        }
        self.finished.withLock { $0 = true }
        self.report.finish()
      }
    )
  }

  func lock(_ locked: Bool) {
    report.yield(locked)
  }
}
