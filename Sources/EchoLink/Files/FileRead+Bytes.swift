import Foundation
import Synchronization

extension FileRead {
  /// One file's bytes held in memory, read from their start.
  ///
  /// - Parameter bytes: The bytes.
  /// - Returns: The read.
  public static func bytes(_ bytes: Data) -> FileRead {
    let cursor = Cursor()
    return FileRead(read: { cursor.next($0, of: bytes) }, close: {})
  }

  // How far a read of bytes in memory has got. A class, as its `Mutex` can't be copied.
  private final class Cursor: Sendable {
    private let offset = Mutex(0)

    func next(_ count: Int, of bytes: Data) -> Data {
      offset.withLock { offset in
        let start = bytes.startIndex + offset
        let end = min(start + max(0, count), bytes.endIndex)
        offset = end - bytes.startIndex
        return Data(bytes[start..<end])
      }
    }
  }
}
