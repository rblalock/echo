import Foundation

/// What an install checks under the folder lock before it swaps a staged copy in. The tests hand in their own.
struct HandoffChecks {
  /// Whether the installed app is the very code this process runs, so a copy someone else changed is never replaced.
  let isRunning: (URL) async -> Bool
  /// Checks the staged copy's signature and version once more, right before the swap.
  let verify: (URL) async throws(UpdateFailure) -> Void
  /// Whether another process, in any account, runs from the installed app.
  let othersRunning: (URL) async -> Bool

  /// The checks for `release`, from `source`.
  ///
  /// - Parameters:
  ///   - release: The release the feed signed.
  ///   - source: The feed and signature it came from.
  /// - Returns: The checks.
  static func live(release: UpdateRelease, source: UpdateSource) -> Self {
    Self(
      isRunning: { await source.signer.runs($0) },
      verify: { app throws(UpdateFailure) in try await source.verify(app: app, as: release) },
      othersRunning: { await RunningCopies.others(in: $0) }
    )
  }
}
