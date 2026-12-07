import Darwin
import Foundation

/// The update's disk image, mounted read-only and unbrowsed in a private folder only this account can read, so nothing
/// but Echo sees or opens it.
nonisolated struct DiskImage: Sendable {
  /// Where it is mounted.
  let mount: URL

  /// Mounts `image`.
  ///
  /// - Parameter image: The verified image.
  /// - Returns: The mounted image.
  /// - Throws: ``UpdateFailure/save`` when the mount folder can't be made, ``UpdateFailure/invalid`` when the image
  ///   doesn't mount; a cancelled mount is ejected again.
  static func attach(_ image: URL) async throws(UpdateFailure) -> Self {
    let mount = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    do {
      try FileManager.default.createDirectory(
        at: mount,
        withIntermediateDirectories: false,
        attributes: [.posixPermissions: UpdateFiles.privateMode]
      )
    } catch { throw .save }
    let attached = Self(mount: mount)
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
  /// - Throws: ``UpdateFailure/eject`` when it stays mounted.
  func detach() async throws(UpdateFailure) {
    if isMounted {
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
    // Unsafe: Swift keeps the path alive for rmdir, which removes only an empty, unmounted directory.
    _ = unsafe rmdir(mount.path)
  }

  // An unmounted mount point is an empty folder.
  private var isMounted: Bool {
    (try? FileManager.default.contentsOfDirectory(atPath: mount.path))?.isEmpty == false
  }
}
