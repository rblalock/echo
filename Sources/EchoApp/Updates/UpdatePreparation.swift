import Foundation

/// Gets a release ready to install: its image downloaded and checked against the feed, then the app in it checked and
/// staged beside the installed one.
enum UpdatePreparation {
  /// Downloads, verifies and stages `release`.
  ///
  /// - Parameters:
  ///   - release: The release the feed signed.
  ///   - source: The feed and signature it came from.
  ///   - transport: How the image is fetched.
  ///   - installed: The installed app.
  ///   - build: The installed app's build.
  ///   - show: Shows each phase as it begins, and the download's progress.
  /// - Returns: The staged copy.
  /// - Throws: ``UpdateFailure/location`` before anything is fetched when Echo can't update where it is, else why it
  ///   couldn't be downloaded, verified or staged; nothing is left behind.
  static func prepare(
    _ release: UpdateRelease,
    from source: UpdateSource,
    through transport: UpdateTransport,
    installed: URL,
    build: String,
    show: @escaping (UpdatePhase) -> Void
  ) async throws(UpdateFailure) -> StagedUpdate {
    guard StagedUpdate.canInstall(at: installed) else { throw .location }
    let image = try await source.download(release, through: transport) { received in
      guard !Task.isCancelled else { return }
      show(.downloading(release, received))
    }
    defer { try? FileManager.default.removeItem(at: image) }
    guard !Task.isCancelled else { throw .invalid }
    show(.verifying(release))
    try await source.verify(image: image, as: release)
    guard !Task.isCancelled else { throw .invalid }
    show(.preparing)
    return try await StagedUpdate.prepare(
      image: image,
      release: release,
      installed: installed,
      source: source,
      previousBuild: build
    )
  }
}
