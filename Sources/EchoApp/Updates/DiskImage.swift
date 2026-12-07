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
      try await attached.detach()
      throw error
    }
    return attached
  }

  /// Ejects the image and removes its folder, even when the update was cancelled.
  ///
  /// - Throws: ``UpdateFailure/eject`` when it stays mounted, leaving its folder to the leftover sweep.
  func detach() async throws(UpdateFailure) {
    defer { lock.release() }
    try await Self.clear(folder)
  }

  /// Ejects and removes an image folder no copy of Echo holds any more: one left by a copy that ended, or whose ejects
  /// both failed. A folder still locked is in use, and left alone.
  ///
  /// - Parameter folder: The image's folder.
  static func sweep(_ folder: URL) async {
    guard let lock = try? FolderLock(on: folder) else { return }
    defer { lock.release() }
    do throws(UpdateFailure) {
      try await clear(folder)
    } catch {
      Log.updates.notice("An update's disk image stayed mounted: \(String(describing: error), privacy: .public)")
    }
  }

  // Ejects what is mounted in `folder`, if anything, and removes the folder once nothing is.
  private static func clear(_ folder: URL) async throws(UpdateFailure) {
    let mount = folder.appending(path: UpdateFiles.mountPoint, directoryHint: .isDirectory)
    if isMounted(mount) {
      do {
        try await ChildProcess.run(
          "/usr/bin/hdiutil",
          ["detach", mount.path],
          failing: .eject,
          stopsWhenCancelled: false
        )
      } catch {
        // Only Echo uses this private, read-only mount, and nothing reads from it any more.
        try await ChildProcess.run(
          "/usr/bin/hdiutil",
          ["detach", "-force", mount.path],
          failing: .eject,
          stopsWhenCancelled: false
        )
      }
    }
    // Unsafe: Swift keeps each path alive for rmdir, which removes only an empty, unmounted directory.
    _ = unsafe rmdir(mount.path)
    _ = unsafe rmdir(folder.path)
  }

  // An unmounted mount point is an empty folder.
  private static func isMounted(_ mount: URL) -> Bool {
    (try? FileManager.default.contentsOfDirectory(atPath: mount.path))?.isEmpty == false
  }
}
