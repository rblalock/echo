import EchoLink
import Foundation
import Synchronization

/// A picture the viewer pastes, received into memory: it goes on the clipboard and never touches the disk. It takes one
/// file at the top and nothing else. A class, as its `Mutex` can't be copied.
final class PastedPicture: Sendable {
  private let state: Mutex<(bytes: Data, made: Bool)>

  /// Room for a picture of this many bytes.
  ///
  /// - Parameter bytes: The bytes offered, at most ``DropGate/longestPicture``.
  init(expecting bytes: UInt64) {
    state = Mutex((Data(capacity: Int(min(bytes, DropGate.longestPicture))), false))
  }

  /// The picture's bytes as they came.
  var bytes: Data {
    state.withLock { $0.bytes }
  }

  /// Where the transfer is written: one file, in memory.
  var store: FileStore {
    FileStore(
      folder: { _ in false },
      file: { path in
        let first = self.state.withLock { state in
          defer { state.made = true }
          return !state.made
        }
        guard path.count == 1, first else {
          return nil
        }
        return FileWrite(
          write: { bytes in
            self.state.withLock { $0.bytes.append(bytes) }
            return true
          },
          close: { true }
        )
      },
      link: { _, _ in false },
      settle: { _, _, _ in true },
      discard: { self.state.withLock { $0.bytes = Data() } }
    )
  }
}
