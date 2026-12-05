import Foundation
import Synchronization

/// A picture copied on the other Mac, received into memory: it goes on the clipboard and never touches the disk. It
/// takes one file at the top and nothing else. A class, as its `Mutex` can't be copied.
public final class HeldPicture: Sendable {
  /// The most a picture may take, in bytes: it is held in memory, never written, until it is on the clipboard.
  public static let longest: UInt64 = 64 << 20
  /// The name a picture goes by while it is sent, as the files of a copy go by theirs.
  public static let name = "Picture.png"
  // The eight bytes every PNG starts with.
  private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

  private let state: Mutex<(bytes: Data, made: Bool)>

  /// Room for a picture of this many bytes.
  ///
  /// - Parameter bytes: The bytes offered, at most ``longest``.
  public init(expecting bytes: UInt64) {
    state = Mutex((Data(capacity: Int(min(bytes, Self.longest))), false))
  }

  /// Whether a picture's bytes are a PNG, as the clipboard is told they are; anything else isn't put there.
  ///
  /// - Parameter bytes: The bytes that arrived.
  /// - Returns: Whether they start as a PNG does.
  public static func isPNG(_ bytes: Data) -> Bool {
    bytes.starts(with: pngSignature)
  }

  /// The picture's bytes as they came.
  public var bytes: Data {
    state.withLock { $0.bytes }
  }

  // Writes at the picture's end.
  private var appending: FileWrite {
    FileWrite(
      write: { bytes in
        self.state.withLock { $0.bytes.append(bytes) }
        return true
      },
      close: { true }
    )
  }

  /// Where the transfer is written: one file, in memory.
  public var store: FileStore {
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
        return self.appending
      },
      reopen: { path, length in
        guard path.count == 1 else {
          return nil
        }
        let kept = self.state.withLock { state in
          guard state.made, UInt64(state.bytes.count) >= length else {
            return false
          }
          state.bytes = state.bytes.prefix(Int(length))
          return true
        }
        return kept ? self.appending : nil
      },
      read: { path in
        let (made, bytes) = self.state.withLock { ($0.made, $0.bytes) }
        return path.count == 1 && made ? .bytes(bytes) : nil
      },
      link: { _, _ in false },
      settle: { _, _, _ in true },
      discard: { self.state.withLock { $0.bytes = Data() } }
    )
  }
}
