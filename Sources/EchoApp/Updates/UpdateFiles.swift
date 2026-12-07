import Foundation

/// The names of what the updater writes beside the installed app, and who may read it.
nonisolated enum UpdateFiles {
  /// Only this account reads or writes what the updater keeps.
  static let privateMode = 0o700
  /// The app's name inside a folder the updater made.
  static let app = "Echo.app"
  /// The journal of an install under way, in its pending folder.
  static let journal = "transaction.json"
  /// The new copy's process, once it has opened, as "id pid".
  static let launching = "launching"
  /// The new copy's process, once it is ready, as "id pid".
  static let ready = "ready"
  /// Written when the old copy gave up on the launch, so a late one quits.
  static let withdrawn = "withdrawn"
  /// The start of a staging folder's name.
  static let stagingPrefix = ".Echo-update-"
  /// The start of a finished install's folder on its way out.
  static let retiredPrefix = ".Echo-retired-update-"
  /// The start of a set-aside journal's folder.
  static let setAsidePrefix = ".Echo-previous-update-"
  /// The start of a disk image's private folder, in the temporary folder.
  static let imagePrefix = ".Echo-update-image-"
  /// The mount point inside a disk image's folder.
  static let mountPoint = "mount"

  /// A new folder beside `installed` for a staged copy.
  static func staging(beside installed: URL) -> URL {
    installed.deletingLastPathComponent()
      .appending(path: stagingPrefix + UUID().uuidString, directoryHint: .isDirectory)
  }

  /// A new folder in `temporary` for a disk image's mount point.
  static func image(in temporary: URL) -> URL {
    temporary.appending(path: imagePrefix + UUID().uuidString, directoryHint: .isDirectory)
  }

  /// The folder an install under way keeps its journal and the previous copy in.
  static func pending(for installed: URL) -> URL {
    installed.deletingLastPathComponent()
      .appending(path: ".\(installed.lastPathComponent).pending-update", directoryHint: .isDirectory)
  }

  /// A new folder beside `installed` for a finished install, on its way out: anything left under this name is Echo's
  /// to remove.
  static func retired(beside installed: URL) -> URL {
    installed.deletingLastPathComponent()
      .appending(path: retiredPrefix + UUID().uuidString, directoryHint: .isDirectory)
  }

  /// A new folder beside `installed` for a journal set aside, kept for ``UpdateLeftovers/setAsideFor``: its backup may
  /// be the only copy of one version.
  static func setAside(beside installed: URL) -> URL {
    installed.deletingLastPathComponent()
      .appending(path: setAsidePrefix + UUID().uuidString, directoryHint: .isDirectory)
  }
}
