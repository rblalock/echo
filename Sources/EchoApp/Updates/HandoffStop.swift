import AppKit
import EchoLink

/// Stopping a copy of Echo the handoff opened, never this one: asked to quit, then waited for, even when the install
/// that asked was cancelled.
enum HandoffStop {
  /// Asks `app` to quit and waits at most ``HandoffLaunch/launchLimit`` for it to go.
  ///
  /// - Parameters:
  ///   - app: The copy.
  ///   - pause: Waits out the limit.
  /// - Throws: ``UpdateFailure/unstopped`` when it is still running after the limit.
  static func stop(
    _ app: NSRunningApplication,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(UpdateFailure) {
    guard !app.isTerminated, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
      app.bundleIdentifier == Configuration.bundleID
    else { return }
    app.terminate()
    // Unstructured: waiting for the copy to go must finish even when Quit cancelled the install that asked.
    let stopped = await Task { await terminated(app, pause: pause) }
      .value
    guard stopped else { throw .unstopped }
  }

  private static func terminated(
    _ app: NSRunningApplication,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async -> Bool {
    let (ends, ended) = AsyncStream<Void>.makeStream()
    let watch = app.observe(\.isTerminated, options: [.initial, .new]) { app, _ in
      if app.isTerminated {
        ended.finish()
      }
    }
    defer { watch.invalidate() }
    do {
      let ending: @Sendable () async throws(UpdateFailure) -> Void = {
        for await _ in ends {}
      }
      try await withDeadline(
        HandoffLaunch.launchLimit,
        failure: UpdateFailure.unstopped,
        cancelled: .unstopped,
        pause: pause,
        ending
      )
      return true
    } catch { return false }
  }
}
