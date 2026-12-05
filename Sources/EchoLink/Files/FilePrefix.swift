import CryptoKit
import EchoWire
import Foundation

/// A file's first bytes, read and hashed: what proves the bytes a receiver holds of a file cut short are the sender's
/// file's own, so the rest can follow them.
enum FilePrefix {
  // A mebibyte a read: SHA-256 ran at 3.3 GB/s in pieces of 64 KiB, 1 MiB and 4 MiB alike (macOS 27, M5 Pro), so the
  // size only keeps reads few without holding much.
  private static let piece = 1 << 20

  /// The SHA-256 of no bytes: what a receiver holding none of a file says.
  static let empty = digest(SHA256())

  /// The SHA-256 of the next `count` bytes of a file open for reading, which is left just after them.
  ///
  /// - Parameters:
  ///   - file: The file, read from where it is.
  ///   - count: How many bytes.
  /// - Returns: The digest; nil when fewer bytes could be read, or the task was cancelled first, as a session ending
  ///   under a long read is.
  static func digest(of file: FileRead, count: UInt64) -> FileDigest? {
    var hash = SHA256()
    var left = count
    while left > 0 {
      guard !Task.isCancelled else {
        return nil
      }
      guard let read = file.read(Int(min(UInt64(piece), left))), !read.isEmpty else {
        return nil
      }
      hash.update(data: read)
      left -= UInt64(read.count)
    }
    return digest(hash)
  }

  private static func digest(_ hash: SHA256) -> FileDigest {
    let digest = Array(hash.finalize())
    return FileDigest(InlineArray { digest[$0] })
  }
}
