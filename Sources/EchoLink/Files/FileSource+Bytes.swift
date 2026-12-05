import Foundation

extension FileSource {
  /// One file held in memory, as a copied picture is sent: nothing is read from the disk, and nothing else is there.
  ///
  /// - Parameters:
  ///   - bytes: The file's bytes.
  ///   - url: Where it is said to be; its name is the name it goes by.
  /// - Returns: The source.
  public static func bytes(_ bytes: Data, at url: URL) -> FileSource {
    let changed = UInt64(max(0, Date.now.timeIntervalSince1970))
    let path = url.path(percentEncoded: false)
    let isIt: @Sendable (URL) -> Bool = { $0.path(percentEncoded: false) == path }
    return FileSource(
      look: { isIt($0) ? .file(size: UInt64(bytes.count), runs: false, changed: changed) : nil },
      list: { _ in nil },
      open: { opened in
        guard isIt(opened) else {
          return nil
        }
        return .bytes(bytes)
      }
    )
  }
}
