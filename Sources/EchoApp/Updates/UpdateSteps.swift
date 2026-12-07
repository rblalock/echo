import Foundation

/// What the updater does to this Mac once it has decided to: install a staged copy, and settle an install whose new
/// copy wouldn't let go. The tests hand in their own.
struct UpdateSteps {
  /// Swaps a staged copy in and opens it: the staged copy, the release the feed signed, and where it came from.
  let install: (StagedUpdate, UpdateRelease, UpdateSource) async throws(UpdateFailure) -> Void
  /// Returns once no copy of Echo but this one runs in this account, or once cancelled.
  let othersGone: () async -> Void
  /// Finishes or undoes an install left pending, as the next launch would, returning whether the previous version was
  /// put back.
  let recover: () async throws(UpdateFailure) -> Bool

  /// The steps for the copy `configuration` describes.
  ///
  /// - Parameter configuration: Where it is installed, and who signs its updates.
  /// - Returns: The steps.
  static func live(_ configuration: Configuration) -> Self {
    let installed = configuration.app
    let signer = configuration.updateSource?.signer
    return Self(
      install: { staged, release, source throws(UpdateFailure) in
        try await UpdateHandoff.install(
          staged,
          checks: .live(release: release, source: source),
          launch: UpdateHandoff.launching(signer: source.signer)
        )
      },
      othersGone: OtherCopies.gone,
      recover: { () throws(UpdateFailure) in
        // Only a build that names its signature installs, so there is always one here.
        guard let signer else { throw .restore }
        return try await UpdateHandoff.recover(at: installed) { await signer.isSigned($0) }
      }
    )
  }
}
