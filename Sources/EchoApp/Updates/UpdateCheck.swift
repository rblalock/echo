import EchoUI
import Foundation

/// One check of the feed, from asking to what the card says: a newer version offered, a moment's note that this one is
/// the newest, or why it couldn't tell. A quiet check says only the first.
struct UpdateCheck {
  /// Reads the feed.
  let steps: UpdateSteps
  /// The note's moment.
  let clock: UpdateClock
  /// This copy's build, which a release must be newer than.
  let build: Int
  /// The macOS it runs on, which a release must run on.
  let macOS: OperatingSystemVersion
  /// Whether the check is still quiet: one the person asks for meanwhile is shown from then on.
  let isQuiet: () -> Bool
  /// Shows what the check found.
  let show: (UpdatePhase) -> Void

  /// Checks `source`, until done or cancelled.
  ///
  /// - Parameter source: The feed.
  func run(_ source: UpdateSource) async {
    do throws(UpdateFailure) {
      let release = try await steps.check(source)
      guard !Task.isCancelled else { return }
      if try release.available(after: build, on: macOS) {
        show(.available(release))
      } else if isQuiet() {
        show(.idle)
      } else {
        show(.current)
        try? await clock.pause(Motion.passingNote)
        guard !Task.isCancelled else { return }
        show(.idle)
      }
    } catch {
      guard !Task.isCancelled else { return }
      show(isQuiet() ? .idle : .failed(error, nil))
    }
  }
}
