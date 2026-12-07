import AppKit
import EchoLink

/// Opening the new copy for an install, or the previous one put back: at most ``openLimit`` for it to open, then
/// ``launchLimit`` for it to say it is ready (``HandoffReadiness``). A copy that doesn't, or that opens only after the
/// wait gave up, is withdrawn and stopped (``HandoffStop``).
enum HandoffLaunch {
  /// The longest the new version takes to open. Launch Services may hold an open while it asks the person something,
  /// and nothing is shared meanwhile: two minutes is time to read a prompt and answer it.
  static let openLimit = Duration.seconds(120)
  /// How long an opened copy has to finish launching, and a copy asked to quit has to go: Echo starts in under a
  /// second, so this is only for a Mac that is struggling.
  static let launchLimit = Duration.seconds(30)

  /// The install's launch: opens the swapped-in copy with the install's identifier, as
  /// ``open(_:transaction:signer:open:ready:pause:)``.
  ///
  /// - Parameter signer: The signature the new copy carries.
  /// - Returns: The launch.
  static func launching(signer: CodeCheck) -> (UpdateTransaction) async throws(UpdateFailure) -> Void {
    { transaction throws(UpdateFailure) in
      try await open(transaction.installed, transaction: transaction, signer: signer)
    }
  }

  /// Opens the Echo at `url` as a new copy and waits for it to say it is ready.
  ///
  /// - Parameters:
  ///   - url: The app to open.
  ///   - transaction: The update it finishes, if any, which it acknowledges.
  ///   - signer: The signature the new copy carries.
  ///   - open: Opens the app.
  ///   - ready: Whether the opened copy became ready; by default, that it finished launching, acknowledged the install
  ///     and runs Echo's signed code from `url`.
  ///   - pause: Waits out ``openLimit``, and the time a copy has to launch or quit.
  /// - Throws: ``UpdateFailure/slowLaunch`` when it didn't open in time, ``UpdateFailure/launch`` when it didn't open
  ///   or become ready, and ``UpdateFailure/unstopped`` when the launch couldn't be withdrawn or the copy stopped.
  static func open(
    _ url: URL,
    transaction: UpdateTransaction? = nil,
    signer: CodeCheck,
    open: @escaping @Sendable (URL, _ arguments: [String]) async throws -> NSRunningApplication = {
      try await Reopen.open($0, arguments: $1)
    },
    ready: ((NSRunningApplication) async -> Bool)? = nil,
    pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
  ) async throws(UpdateFailure) {
    let arguments = transaction.map { [Configuration.updateArgument, $0.id.uuidString] } ?? []
    var opened: NSRunningApplication?
    var failure = UpdateFailure.launch
    let opening: @Sendable () async throws(UpdateFailure) -> NSRunningApplication = { () throws(UpdateFailure) in
      do { return try await open(url, arguments) } catch { throw .launch }
    }
    let late: @Sendable (NSRunningApplication) -> Void = { late in
      // Unstructured: a copy that opened after the wait gave up is stopped, as one that opened in time and wasn't
      // ready is; one given no install would otherwise run beside this one.
      Task { @MainActor in
        do throws(UpdateFailure) {
          try await HandoffStop.stop(late, pause: pause)
        } catch {
          Log.updates.error("A copy that opened late didn't quit: \(String(describing: error), privacy: .public)")
        }
      }
    }
    do {
      // Launch Services can wait for a person at a prompt; the new process gets its own time after that.
      opened = try await withDeadline(
        openLimit,
        failure: UpdateFailure.slowLaunch,
        cancelled: .launch,
        pause: pause,
        lost: late,
        opening
      )
    } catch { failure = error }
    if let opened {
      let isReady =
        if let ready { await ready(opened) } else {
          await HandoffReadiness.wait(
            for: opened,
            at: url,
            handshake: transaction?.handshake,
            signer: signer,
            pause: pause
          )
        }
      if isReady { return }
    }
    let withdrawn: Bool
    do throws(UpdateFailure) {
      try transaction?.handshake.withdraw()
      withdrawn = true
    } catch {
      withdrawn = false
    }
    if let opened { try await HandoffStop.stop(opened, pause: pause) }
    if let pid = transaction?.handshake.launchingPID, pid != opened?.processIdentifier,
      let registered = NSRunningApplication(processIdentifier: pid), await signer.runs(url, pid: pid)
    {
      try await HandoffStop.stop(registered, pause: pause)
    }
    // A launch not withdrawn could still take over later, as a copy that wouldn't stop may.
    guard withdrawn else { throw .unstopped }
    throw failure
  }
}
