import AppKit
import EchoLink

/// The install: the staged copy swapped in under the folder lock, the new version opened and acknowledged, and the
/// previous one put back when it isn't; and, at the next launch, an install a crash cut short finished or undone.
enum UpdateHandoff {
  /// The longest the new version takes to open. Launch Services may hold an open while it asks the person something,
  /// and nothing is shared meanwhile: two minutes is time to read a prompt and answer it.
  static let openLimit = Duration.seconds(120)
  // How long an opened copy has to finish launching, and a copy asked to quit has to go: Echo starts in under a
  // second, so this is only for a Mac that is struggling.
  private static let launchLimit = Duration.seconds(30)

  /// Swaps the staged copy in under the folder lock, opens it, and puts the previous Echo back if it doesn't open.
  /// Cancelled, as by Quit, it gives up as it would on a launch that failed.
  ///
  /// - Parameters:
  ///   - staged: The verified copy beside the installed app.
  ///   - checks: What is checked under the lock before the swap.
  ///   - launch: Opens the swapped-in copy, throwing when it doesn't open and acknowledge in time.
  /// - Throws: Why the update didn't install. The previous Echo is in place, unless it is ``UpdateFailure/restore``;
  ///   no new copy runs, unless it is ``UpdateFailure/unstopped``. The staged copy is kept only for
  ///   ``UpdateFailure/inUse``.
  static func install(
    _ staged: StagedUpdate,
    checks: HandoffChecks,
    launch: (UpdateTransaction) async throws(UpdateFailure) -> Void
  ) async throws(UpdateFailure) {
    let lock: FolderLock
    let transaction: UpdateTransaction
    do throws(UpdateFailure) {
      lock = try FolderLock(for: staged.installed)
    } catch {
      staged.discard()
      throw error
    }
    defer { lock.release() }
    do throws(UpdateFailure) {
      // The copy installed must still be the one this copy staged against, and the very code running here.
      guard (try? AppVersion(at: staged.installed).build) == staged.previousBuild,
        await checks.isRunning(staged.installed)
      else {
        throw .changed
      }
      try await checks.verify(staged.candidate)
      // Last before the swap, as a copy in another account can open while the staged one is checked. The staged copy
      // stays for a try once that copy quits, when it is checked again under the lock.
      guard await !checks.othersRunning(staged.installed) else { throw .inUse }
      transaction = try UpdateTransaction.begin(staged)
    } catch .inUse {
      throw .inUse
    } catch {
      staged.discard()
      throw error
    }
    do throws(UpdateFailure) {
      try transaction.exchange()
    } catch {
      await transaction.retire()
      throw error
    }
    do {
      try await launch(transaction)
    } catch .unstopped {
      // The new copy may still run from the installed app: it stays there, and the next launch finishes or undoes it.
      throw .unstopped
    } catch {
      _ = try transaction.restore()
      await transaction.retire()
      throw error
    }
    // The replacement owns sharing once it is ready. A later launch can retire the acknowledged journal.
    await transaction.retire()
  }

  /// The default launch: opens the swapped-in copy with the install's identifier, as ``reopen(_:transaction:signer:)``.
  ///
  /// - Parameter signer: The signature the new copy carries.
  /// - Returns: The launch.
  static func launching(signer: CodeCheck) -> (UpdateTransaction) async throws(UpdateFailure) -> Void {
    { transaction throws(UpdateFailure) in
      try await reopen(transaction.installed, transaction: transaction, signer: signer)
    }
  }

  /// Finishes or undoes an install a crash cut short: an acknowledged one is kept, any other is undone, and a journal
  /// that no longer describes the two copies is set aside with both kept. A live installer owns recovery while it holds
  /// the folder lock; after a crash, the next launch owns it.
  ///
  /// - Parameters:
  ///   - installed: The installed app.
  ///   - verify: Whether a copy is Echo, signed by its developer.
  /// - Returns: Whether the previous copy was put back, so the running replacement must reopen it.
  /// - Throws: ``UpdateFailure/restore`` when a copy fails its check or the two can't be told apart or swapped back.
  static func recover(at installed: URL, verify: (URL) async -> Bool) async throws(UpdateFailure) -> Bool {
    let pending = UpdateFiles.pending(for: installed)
    guard FileManager.default.fileExists(atPath: pending.path) else { return false }
    let lock: FolderLock
    do { lock = try FolderLock(for: installed) } catch .changed { return false }
    defer { lock.release() }
    // The installer that held the lock may have finished, and retired the journal, since the look above.
    guard FileManager.default.fileExists(atPath: pending.path) else { return false }
    guard await verify(installed) else { throw .restore }
    guard let transaction = try UpdateTransaction.load(at: installed), try !transaction.wasReinstalled() else {
      // The signed installation and journal no longer describe a known pair. Keep both copies.
      _ = try UpdateTransaction.setAside(at: installed)
      return false
    }
    guard await verify(transaction.backup) else { throw .restore }
    if transaction.handshake.acknowledged, try transaction.exchanged() {
      await transaction.retire()
      return false
    }
    let restored = try transaction.restore()
    await transaction.retire()
    return restored
  }

  /// Opens the Echo at `url` as a new copy and waits for it to say it is ready: at most ``openLimit`` for it to open,
  /// then half a minute to finish launching. A copy that doesn't, or that opens only after the wait gave up, is
  /// withdrawn and stopped.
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
  static func reopen(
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
          try await stop(late, pause: pause)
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
          await untilReady(opened, url, transaction?.handshake, signer, pause: pause)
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
    if let opened { try await stop(opened, pause: pause) }
    if let pid = transaction?.handshake.launchingPID, pid != opened?.processIdentifier,
      let registered = NSRunningApplication(processIdentifier: pid), await signer.runs(url, pid: pid)
    {
      try await stop(registered, pause: pause)
    }
    // A launch not withdrawn could still take over later, as a copy that wouldn't stop may.
    guard withdrawn else { throw .unstopped }
    throw failure
  }

  // Waits for the opened copy to finish launching and, given an install, to say it is ready (``LaunchReadiness``); then
  // checks it runs Echo's signed code from `url`. Woken by the copy's launch and end, and by the handshake's files.
  private static func untilReady(
    _ app: NSRunningApplication,
    _ url: URL,
    _ handshake: UpdateHandshake?,
    _ signer: CodeCheck,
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
      try await withDeadline(launchLimit, failure: UpdateFailure.launch, cancelled: .launch, pause: pause, readiness)
    } catch { return false }
    return await signer.runs(url, pid: app.processIdentifier)
  }

  // Asks a copy of Echo, never this one, to quit, and waits for it to, even when the install was cancelled.
  private static func stop(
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
        launchLimit,
        failure: UpdateFailure.unstopped,
        cancelled: .unstopped,
        pause: pause,
        ending
      )
      return true
    } catch { return false }
  }
}
