import EchoLink
import Foundation

/// Echo's kept folder, where the files a drop hands over stay for as long as ``Keeping`` says, each drop in a folder of
/// its own named for when it came: an app that took the drop may read them later by their path.
enum KeptFolder {
  // Only the person here may look in.
  private static let ownerOnly = 0o700

  /// Moves the items that arrived into a new folder of their own in the kept folder.
  ///
  /// - Parameters:
  ///   - items: The items, where they arrived.
  ///   - root: The kept folder.
  ///   - now: Now, which names the new folder.
  /// - Returns: Where each item is now: in the kept folder, or where it arrived if it couldn't be moved.
  static func keep(_ items: [URL], in root: URL, now: Date) -> [URL] {
    guard let folder = folder(in: root, for: now) else {
      return items
    }
    return items.map { item in
      let place = folder.appending(path: item.lastPathComponent)
      return (try? FileManager.default.moveItem(at: item, to: place)) == nil ? item : place
    }
  }

  /// Throws away the drops ``Keeping`` says are stale.
  ///
  /// - Parameters:
  ///   - root: The kept folder.
  ///   - now: Now.
  static func prune(_ root: URL, now: Date) {
    let keys: Set<URLResourceKey> = [.creationDateKey, .isDirectoryKey]
    let listed = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys))
    let folders = listed ?? []
    let kept = folders.compactMap { folder -> Keeping.Kept? in
      guard let values = try? folder.resourceValues(forKeys: keys), values.isDirectory == true,
        let made = values.creationDate
      else {
        return nil
      }
      return Keeping.Kept(name: folder.lastPathComponent, made: made, bytes: bytes(in: folder))
    }
    for name in Keeping.stale(kept, now: now) {
      try? FileManager.default.removeItem(at: root.appending(path: name, directoryHint: .isDirectory))
    }
  }

  // A new folder named for the moment, numbered as Finder numbers a copy when one of that name is there.
  private static func folder(in root: URL, for now: Date) -> URL? {
    let manager = FileManager.default
    let attributes: [FileAttributeKey: Any] = [.posixPermissions: ownerOnly]
    guard (try? manager.createDirectory(at: root, withIntermediateDirectories: true, attributes: attributes)) != nil
    else {
      return nil
    }
    let name = Self.name(for: now)
    for number in 1...FreeName.most {
      let candidate = number == 1 ? name : FreeName.numbered(name, number)
      let folder = root.appending(path: candidate, directoryHint: .isDirectory)
      if (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)) != nil {
        return folder
      }
    }
    return nil
  }

  // As a screenshot is named, so the path an app was handed says when it came: "2026-12-04 at 10.31.05".
  private static func name(for now: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
    return formatter.string(from: now)
  }

  // The room the files in a folder take on disk.
  private static func bytes(in folder: URL) -> UInt64 {
    let key = URLResourceKey.totalFileAllocatedSizeKey
    let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [key])
    var total: UInt64 = 0
    while let item = items?.nextObject() as? URL {
      let size = (try? item.resourceValues(forKeys: [key]))?.totalFileAllocatedSize ?? 0
      let (sum, over) = total.addingReportingOverflow(UInt64(max(0, size)))
      total = over ? .max : sum
    }
    return total
  }
}
