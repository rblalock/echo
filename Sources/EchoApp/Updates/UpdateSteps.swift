import Foundation

/// What the updater does to the network and this Mac, each step a decision of the controller's: check the feed, stage
/// a release, install a staged copy, and settle an install whose new copy wouldn't let go. The tests hand in their own.
struct UpdateSteps {
  /// Reads the feed and checks its signature, returning the release it announces.
  let check: (UpdateSource) async throws(UpdateFailure) -> UpdateRelease
  /// Downloads, verifies and stages a release from a source, showing each phase as it begins.
  let prepare:
    (UpdateRelease, UpdateSource, _ show: @escaping (UpdatePhase) -> Void) async throws(UpdateFailure) ->
      StagedUpdate
  /// Swaps a staged copy in and opens it: the staged copy, the release the feed signed, and where it came from.
  let install: (StagedUpdate, UpdateRelease, UpdateSource) async throws(UpdateFailure) -> Void
  /// Returns once no copy of Echo but this one runs in this account, or once cancelled.
  let othersGone: () async -> Void
  /// Finishes or undoes an install left pending, as the next launch would, returning whether the previous version was
  /// put back.
  let recover: () async throws(UpdateFailure) -> Bool

  /// The steps for the copy `configuration` describes.
  ///
  /// - Parameters:
  ///   - configuration: Where it is installed, its build, and who signs its updates.
  ///   - transport: How the feed and image are fetched.
  /// - Returns: The steps.
  static func live(_ configuration: Configuration, transport: UpdateTransport) -> Self {
    let installed = configuration.app
    let build = configuration.build
    let signer = configuration.updateSource?.signer
    return Self(
      check: { source throws(UpdateFailure) in try await source.check(through: transport) },
      prepare: { release, source, show throws(UpdateFailure) in
        try await UpdatePreparation.prepare(
          release,
          from: source,
          through: transport,
          installed: installed,
          build: build,
          show: show
        )
      },
      install: { staged, release, source throws(UpdateFailure) in
        try await UpdateHandoff.install(
          staged,
          checks: .live(release: release, source: source),
          launch: HandoffLaunch.launching(signer: source.signer)
        )
      },
      othersGone: OtherCopies.gone,
      recover: { () throws(UpdateFailure) in
        // Only a build that names its signature installs, so there is always one here.
        guard let signer else { throw .restore }
        return try await UpdateRecovery.recover(at: installed) { await signer.isSigned($0) }
      }
    )
  }
}
