import AppKit
import EchoLink

/// Waiting for a copy opened to take over to say it is ready: finished launching and, given an install, acknowledged
/// it (``LaunchReadiness``), then checked to run Echo's signed code from where it was opened.
enum HandoffReadiness {
  /// Waits at most ``HandoffLaunch/launchLimit`` for `app` to be ready, woken by its launch and end, and by the
  /// handshake's files.
  ///
  /// - Parameters:
  ///   - app: The opened copy.
  ///   - url: Where it was opened from.
  ///   - handshake: The install it acknowledges, if any.
  ///   - signer: The signature it carries.
  ///   - pause: Waits out the limit.
  /// - Returns: Whether it became ready.
  static func wait(
    for app: NSRunningApplication,
    at url: URL,
    handshake: UpdateHandshake?,
    signer: CodeCheck,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async -> Bool {
    guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
      app.bundleIdentifier == Configuration.bundleID
    else { return false }
    let (changes, changed) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let launched = app.observe(\.isFinishedLaunching, options: [.initial, .new]) { _, _ in changed.yield() }
    let ended = app.observe(\.isTerminated, options: [.new]) { _, _ in changed.yield() }
    let files: FolderWatch?
    if let handshake {
      // Without the folder's events a ready written after launching would go unheard: the launch fails instead.
      guard let watch = FolderWatch(handshake.folder, changed: { changed.yield() }) else { return false }
      files = watch
    } else {
      files = nil
    }
    defer {
      launched.invalidate()
      ended.invalidate()
      files?.stop()
    }
    let readiness: @Sendable () async throws(UpdateFailure) -> Void = { () throws(UpdateFailure) in
      for await _ in changes {
        let acknowledged = handshake?.isReady(app.processIdentifier) ?? true
        switch LaunchReadiness.of(
          launched: app.isFinishedLaunching,
          ended: app.isTerminated,
          acknowledged: acknowledged
        )
        {
        case .ready: return
        case .failed: throw .launch
        case .waiting: continue
        }
      }
      throw .launch
    }
    do {
      try await withDeadline(
        HandoffLaunch.launchLimit,
        failure: UpdateFailure.launch,
        cancelled: .launch,
        pause: pause,
        readiness
      )
    } catch { return false }
    return await signer.runs(url, pid: app.processIdentifier)
  }
}
