import Foundation

/// A verified copy of the new version, staged in a private folder beside the installed app, on the same volume, so the
/// install can swap the two in one step. After the swap the staged path holds the previous version.
nonisolated struct StagedUpdate: Sendable {
  /// The staging folder, which only this account reads.
  let folder: URL
  /// The new version in it.
  let candidate: URL
  /// The installed app it replaces.
  let installed: URL
  /// The installed app's build when the copy was staged: a different one by the swap means someone else changed it.
  let previousBuild: String

  /// Whether Echo can update itself at `installed`: an app in a folder this account can write, not a translocated
  /// copy, which is read-only and thrown away.
  static func canInstall(at installed: URL) -> Bool {
    installed.pathExtension == "app" && !Configuration.isTranslocated(installed)
      && FileManager.default.isWritableFile(atPath: installed.deletingLastPathComponent().path)
  }

  /// Stages the app in a verified image beside `installed`, once it passes every check Echo and Gatekeeper make.
  ///
  /// - Parameters:
  ///   - image: The image, its size and hash already checked against the feed.
  ///   - release: The release the feed signed.
  ///   - installed: The installed app.
  ///   - source: The feed and signature it came from.
  ///   - previousBuild: The installed app's build.
  /// - Returns: The staged copy.
  /// - Throws: Why it couldn't be staged; nothing is left behind.
  @concurrent static func prepare(
    image: URL,
    release: UpdateRelease,
    installed: URL,
    source: UpdateSource,
    previousBuild: String
  ) async throws(UpdateFailure) -> Self {
    guard canInstall(at: installed) else { throw .location }
    let folder = UpdateFiles.staging(beside: installed)
    do {
      try FileManager.default.createDirectory(
        at: folder,
        withIntermediateDirectories: false,
        attributes: [.posixPermissions: UpdateFiles.privateMode]
      )
    } catch { throw .location }
    let candidate = folder.appending(path: UpdateFiles.app, directoryHint: .isDirectory)
    do throws(UpdateFailure) {
      try await CodeCheck.assessImage(image)
      try await copyApp(from: image, to: candidate)
      guard !Task.isCancelled else { throw .invalid }
      try await source.verify(app: candidate, as: release)
      try await CodeCheck.assess(candidate)
      // Gatekeeper has nothing left to check: the copy passed the assessment it makes on first open. Quarantined, the
      // copy would wait at the Open prompt with no one there, and run translocated, from a read-only copy elsewhere.
      // The copy took the image's quarantine with it, so the checks above ran on it as a download; only now that they
      // passed does it go.
      try await ChildProcess.run(
        "/usr/bin/xattr",
        ["-d", "-r", "-s", "com.apple.quarantine", candidate.path],
        failing: .save
      )
      return Self(folder: folder, candidate: candidate, installed: installed, previousBuild: previousBuild)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  // Copies Echo out of the mounted image, and ejects it, even when cancelled.
  private static func copyApp(from image: URL, to candidate: URL) async throws(UpdateFailure) {
    let mounted = try await DiskImage.attach(image)
    do throws(UpdateFailure) {
      let app = mounted.mount.appending(path: UpdateFiles.app, directoryHint: .isDirectory)
      guard (try? app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else {
        throw .invalid
      }
      try await ChildProcess.run("/usr/bin/ditto", [app.path, candidate.path], failing: .save)
    } catch {
      try await mounted.detach()
      throw error
    }
    try await mounted.detach()
  }

  /// Removes the staged copy.
  func discard() {
    try? FileManager.default.removeItem(at: folder)
  }
}
