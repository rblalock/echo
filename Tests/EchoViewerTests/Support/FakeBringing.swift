import EchoLink
import EchoTestSupport
import Foundation
import Synchronization

@testable import EchoViewer

/// Where fetched files arrive in memory: they arrive in a tree under `/in`, are kept under `/kept`, and keeping,
/// copying and showing are recorded in order; the clipboard takes them unless told otherwise.
final class FakeBringing: Sendable {
  let tree = FileTree()
  /// What was done, in order: "keep", "copy", "reveal".
  let events = Recorder<String>()
  /// What went to the clipboard, with the change count it was taken at.
  let copied = Recorder<(files: ClipboardFiles, since: Int)>()
  /// Whether the clipboard takes what comes, as when nothing was copied here since.
  let takes = Mutex(true)

  var bringing: Bringing {
    let folder = ArrivalFolder(
      room: { .max },
      arrival: { (self.tree.store(at: "/in"), URL(filePath: "/in")) },
      keep: { items in
        self.events.record("keep")
        let kept = URL(filePath: "/kept")
        return items.map { kept.appending(path: $0.lastPathComponent) }
      },
      reveal: { _ in self.events.record("reveal") },
      clear: {}
    )
    return Bringing(folder: folder) { files, since in
      self.events.record("copy")
      self.copied.record((files, since))
      return self.takes.withLock { $0 }
    }
  }
}
