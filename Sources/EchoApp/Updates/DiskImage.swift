import Darwin
import Foundation

/// The update's disk image, mounted read-only and unbrowsed in a private folder only this account can read, so nothing
/// but Echo sees or opens it. The folder is locked while the image is this copy's, so one left mounted after Echo
/// ended, or after both ejects failed, is the leftover sweep's (``sweep(_:)``).
nonisolated struct DiskImage: Sendable {
  /// Where it is mounted.
  let mount: URL
  private let folder: URL
  private let lock: FolderLock

  /// Mounts `image`.
  ///
  /// - Parameter image: The verified image.
  /// - Returns: The mounted image.
  /// - Throws: ``UpdateFailure/save`` when its folder can't be made, ``UpdateFailure/invalid`` when the image doesn't
  ///   mount; a cancelled mount is ejected again.
  static func attach(_ image: URL) async throws(UpdateFailure) -> Self {
    let folder = UpdateFiles.image(in: FileManager.default.temporaryDirectory)
    let mount = folder.appending(path: UpdateFiles.mountPoint, directoryHint: .isDirectory)
    let lock: FolderLock
    do {
      try FileManager.default.createDirectory(
        at: mount,
        withIntermediateDirectories: true,
        attributes: [.posixPermissions: UpdateFiles.privateMode]
      )
      lock = try FolderLock(on: folder)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw .save
    }
    let attached = Self(mount: mount, folder: folder, lock: lock)
    do throws(UpdateFailure) {
      try await ChildProcess.run(
        "/usr/bin/hdiutil",
        ["attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path, image.path],
        failing: .invalid
      )
    } catch {
      // A stopped attach may still have mounted the image.
      await attached.detach()
      throw error
    }
    return attached
  }

  /// Ejects the image and removes its folder, even when the update was cancelled. One that stays mounted is noted and
  /// left to the leftover sweep: the copy from it is already made, or the update already failed.
  func detach() async {
    defer { lock.release() }
    if !(await Self.clear(folder)) {
      Log.updates.notice("An update's disk image stayed mounted, for the next launch to eject")
    }
  }

  /// Ejects and removes an image folder no copy of Echo holds any more: one left by a copy that ended, or whose ejects
  /// both failed. A folder still locked is in use, and left alone.
  ///
  /// - Parameter folder: The image's folder.
  static func sweep(_ folder: URL) async {
    guard let lock = try? FolderLock(on: folder) else { return }
    defer { lock.release() }
    if !(await clear(folder)) {
      Log.updates.notice("A disk image an earlier update left stayed mounted")
    }
  }

  // Ejects what is mounted in `folder`, if anything, and removes the folder once nothing is: whether it is gone.
  private static func clear(_ folder: URL) async -> Bool {
    let mount = folder.appending(path: UpdateFiles.mountPoint, directoryHint: .isDirectory)
    if isMounted(mount, in: folder) {
      let ejected = await ChildProcess.succeeds("/usr/bin/hdiutil", ["detach", mount.path], stopsWhenCancelled: false)
      // Only Echo uses this private, read-only mount, and nothing reads from it any more: it may be forced.
      if !ejected {
        _ = await ChildProcess.succeeds(
          "/usr/bin/hdiutil",
          ["detach", "-force", mount.path],
          stopsWhenCancelled: false
        )
      }
      guard !isMounted(mount, in: folder) else { return false }
    }
    // Unsafe: Swift keeps each path alive for rmdir, which removes only an empty, unmounted directory.
    let removedMount = unsafe rmdir(mount.path) == 0
    let removedFolder = unsafe rmdir(folder.path) == 0
    return removedMount && removedFolder
  }

  // A volume mounted on the mount point puts it on another device than the folder holding it.
  private static func isMounted(_ mount: URL, in folder: URL) -> Bool {
    let manager = FileManager.default
    guard let point = try? manager.attributesOfItem(atPath: mount.path)[.systemNumber] as? Int,
      let holder = try? manager.attributesOfItem(atPath: folder.path)[.systemNumber] as? Int
    else { return false }
    return point != holder
  }
}
