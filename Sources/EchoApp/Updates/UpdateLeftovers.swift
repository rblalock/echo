import Foundation

/// What updates left beside the installed app and no longer need, removed at launch under the folder lock: a finished
/// install whose removal was cut short, a staged copy no copy of Echo waits on any more, and a set-aside copy kept long
/// enough to be found. Only this account's own folders are touched.
nonisolated enum UpdateLeftovers {
  /// How old a staged copy is before it is a leftover: a copy waits for a session to end, which a day outlasts; a
  /// later Update stages afresh.
  static let stagedFor: TimeInterval = 86_400
  /// How long a set-aside copy is kept, as it may be the only copy of the version it holds: a month is long enough
  /// for someone who needs it to look.
  static let setAsideFor: TimeInterval = 30 * 86_400

  /// One folder beside the installed app.
  struct Entry: Equatable {
    /// Its name.
    let name: String
    /// Whether it is a folder this account owns, as every folder the updater makes is.
    let isOwnFolder: Bool
    /// When it last changed.
    let modified: Date
  }

  /// Whether `entry` is a leftover Echo made and no longer needs.
  ///
  /// - Parameters:
  ///   - entry: The folder.
  ///   - now: The time now.
  /// - Returns: Whether to remove it.
  static func isLeftover(_ entry: Entry, now: Date) -> Bool {
    guard entry.isOwnFolder else { return false }
    let age = now.timeIntervalSince(entry.modified)
    if entry.name.hasPrefix(UpdateFiles.retiredPrefix) {
      return true
    }
    if entry.name.hasPrefix(UpdateFiles.stagingPrefix) {
      return age >= stagedFor
    }
    return entry.name.hasPrefix(UpdateFiles.setAsidePrefix) && age >= setAsideFor
  }

  /// Removes the leftovers beside `installed`. The folder is listed without the lock, which is taken only to remove,
  /// and not at all while an install holds it.
  ///
  /// - Parameters:
  ///   - installed: The installed app.
  ///   - now: The time now.
  @concurrent static func sweep(beside installed: URL, now: Date = .now) async {
    let manager = FileManager.default
    let folder = installed.deletingLastPathComponent()
    let prefixes = [UpdateFiles.retiredPrefix, UpdateFiles.stagingPrefix, UpdateFiles.setAsidePrefix]
    let found = (try? manager.contentsOfDirectory(atPath: folder.path)) ?? []
    let candidates = found.filter { name in prefixes.contains { name.hasPrefix($0) } }
    guard !candidates.isEmpty, let lock = try? FolderLock(for: installed) else { return }
    defer { lock.release() }
    for name in candidates {
      let url = folder.appending(path: name)
      guard let attributes = try? manager.attributesOfItem(atPath: url.path) else { continue }
      let entry = Entry(
        name: name,
        isOwnFolder: attributes[.type] as? FileAttributeType == .typeDirectory
          && (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == geteuid(),
        modified: attributes[.modificationDate] as? Date ?? now
      )
      guard isLeftover(entry, now: now) else { continue }
      do {
        try manager.removeItem(at: url)
      } catch {
        Log.updates.notice("An update's leftover couldn't be removed: \(String(describing: error), privacy: .public)")
      }
    }
  }
}
