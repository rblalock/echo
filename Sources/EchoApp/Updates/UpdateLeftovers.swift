import Foundation

/// What updates left and no longer need, removed at launch: beside the installed app, under the folder lock, a finished
/// install whose removal was cut short, a staged copy no copy of Echo waits on any more, and a set-aside copy kept long
/// enough to be found; in the temporary folder, a disk image no copy holds. Only this account's own folders are
/// touched.
nonisolated enum UpdateLeftovers {
  /// How old a staged copy is before it is a leftover: a copy waits for a session to end, which a day outlasts; a
  /// later Update stages afresh.
  static let stagedFor = Duration.day
  /// How long a set-aside copy is kept, as it may be the only copy of the version it holds: a month is long enough
  /// for someone who needs it to look.
  static let setAsideFor = Duration.day * 30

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
    let age = Duration.seconds(now.timeIntervalSince(entry.modified))
    if entry.name.hasPrefix(UpdateFiles.retiredPrefix) {
      return true
    }
    if entry.name.hasPrefix(UpdateFiles.stagingPrefix) {
      return age >= stagedFor
    }
    return entry.name.hasPrefix(UpdateFiles.setAsidePrefix) && age >= setAsideFor
  }

  /// Removes the leftovers beside `installed`. The folder is listed without the lock, which is taken only when there is
  /// something of this account's own to remove, and not at all while an install holds it.
  ///
  /// - Parameters:
  ///   - installed: The installed app.
  ///   - now: The time now.
  @concurrent static func sweep(beside installed: URL, now: Date = .now) async {
    let manager = FileManager.default
    let folder = installed.deletingLastPathComponent()
    let prefixes = [UpdateFiles.retiredPrefix, UpdateFiles.stagingPrefix, UpdateFiles.setAsidePrefix]
    let found = (try? manager.contentsOfDirectory(atPath: folder.path)) ?? []
    let leftovers = found.filter { name in
      guard prefixes.contains(where: { name.hasPrefix($0) }),
        let attributes = try? manager.attributesOfItem(atPath: folder.appending(path: name).path)
      else { return false }
      let entry = Entry(
        name: name,
        isOwnFolder: isOwnFolder(attributes),
        modified: attributes[.modificationDate] as? Date ?? now
      )
      return isLeftover(entry, now: now)
    }
    guard !leftovers.isEmpty, let lock = try? FolderLock(for: installed) else { return }
    defer { lock.release() }
    for name in leftovers {
      let url = folder.appending(path: name)
      do {
        try manager.removeItem(at: url)
      } catch {
        Log.updates.notice("An update's leftover couldn't be removed: \(String(describing: error), privacy: .public)")
      }
    }
  }

  /// Ejects and removes the disk images earlier updates left in `temporary`, the folder they are made in: each that no
  /// copy of Echo holds (``DiskImage/sweep(_:)``).
  ///
  /// - Parameter temporary: This account's temporary folder.
  @concurrent static func sweepImages(in temporary: URL) async {
    let found = (try? FileManager.default.contentsOfDirectory(atPath: temporary.path)) ?? []
    for name in found where name.hasPrefix(UpdateFiles.imagePrefix) {
      let folder = temporary.appending(path: name, directoryHint: .isDirectory)
      guard let attributes = try? FileManager.default.attributesOfItem(atPath: folder.path), isOwnFolder(attributes)
      else { continue }
      await DiskImage.sweep(folder)
    }
  }

  // A folder this account owns, as every folder the updater makes is.
  private static func isOwnFolder(_ attributes: [FileAttributeKey: Any]) -> Bool {
    attributes[.type] as? FileAttributeType == .typeDirectory
      && (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == geteuid()
  }
}
