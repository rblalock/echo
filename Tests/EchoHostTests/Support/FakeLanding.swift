import CoreGraphics
import EchoLink
import EchoTestSupport
import Foundation
import Synchronization

@testable import EchoHost

/// Where files land in memory: they arrive in a tree, are kept under `/kept`, the point shows whatever spot the test
/// sets, and keeping, saving, showing and clearing are recorded.
final class FakeLanding: Sendable {
  let tree = FileTree()
  let room = Mutex<Int64?>(Int64.max)
  let under = Mutex(DropSpot(window: 7))
  let kept = Mutex<[[URL]]>([])
  let saved = Mutex<[(items: [URL], folder: URL)]>([])
  let revealed = Mutex<[[URL]]>([])
  let cleared = Mutex(0)

  var landing: Landing {
    let folder = ArrivalFolder(
      room: { self.room.withLock { $0 } },
      arrival: { (self.tree.store(at: "/arriving"), URL(filePath: "/arriving")) },
      keep: { items in
        self.kept.withLock { $0.append(items) }
        let folder = URL(filePath: "/kept")
        return items.map { folder.appending(path: $0.lastPathComponent) }
      },
      reveal: { items in self.revealed.withLock { $0.append(items) } },
      clear: { self.cleared.withLock { $0 += 1 } }
    )
    return Landing(
      folder: folder,
      spot: { _ in self.under.withLock { $0 } },
      save: { items, folder in
        self.saved.withLock { $0.append((items, folder)) }
        return items.first?.lastPathComponent
      }
    )
  }
}
