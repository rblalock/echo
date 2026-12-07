import Foundation

/// What a launch does about updates: a copy opened to finish an update says it is launching, and quits if the update
/// gave up on it; an update the last copy left unfinished is finished or undone before startup; and once started, a
/// copy that finished an update says it is ready, which hands sharing to it.
enum UpdateLaunch {
  /// What a copy does about the update it was opened with, if any.
  enum Registration {
    /// It starts as any copy does.
    case ordinary
    /// It registered as the update's new copy, and confirms through this handshake once started.
    case handingOver(UpdateHandshake)
    /// It quits.
    case quit
  }

  /// What comes after recovery.
  enum Outcome: Equatable {
    /// Start this copy, with what recovery couldn't do, if anything, for the card to say.
    case start(UpdateFailure?)
    /// The previous version was put back and opened in this copy's place: quit.
    case quit
  }

  /// A copy opened to finish an update registers as launching, when the update is still under way for it
  /// (``HandoffClaim``).
  ///
  /// - Parameter configuration: This copy's settings, with the update it was opened with, if any.
  /// - Returns: What it does next.
  static func register(_ configuration: Configuration) -> Registration {
    guard let asked = configuration.updateLaunchID else { return .ordinary }
    // A pending folder that can't be read names no install this copy could finish.
    let transaction = try? UpdateTransaction.load(at: configuration.app)
    let handshake = transaction?.handshake
    let claim = HandoffClaim.of(
      asked: asked,
      underWay: transaction?.id,
      swapped: (try? transaction?.exchanged()) == true,
      withdrawn: handshake.map { !$0.acceptsLaunch } ?? false,
      registered: handshake?.launchingPID != nil
    )
    switch (claim, handshake) {
    case (.takeOver, .some(let handshake)):
      do throws(UpdateFailure) {
        try handshake.register(pid: ProcessInfo.processInfo.processIdentifier)
        return .handingOver(handshake)
      } catch {
        Log.updates.notice("This copy's update launch was refused: \(String(describing: error), privacy: .public)")
        return .quit
      }
    case (.late, _):
      Log.updates.notice("This copy opened after its update gave up on it")
      return .quit
    case (.ordinary, _), (.takeOver, .none):
      Log.updates.notice("This copy was opened for an update no longer under way, and starts as any copy")
      return .ordinary
    }
  }

  /// Whether an update was left unfinished at this copy's location, so startup waits for ``recover(_:)``.
  static func isUnfinished(_ configuration: Configuration) -> Bool {
    FileManager.default.fileExists(atPath: UpdateFiles.pending(for: configuration.app).path)
  }

  /// Finishes or undoes an update left unfinished, checking both copies' signatures before either is swapped.
  ///
  /// - Parameter configuration: This copy's settings.
  /// - Returns: What comes next.
  static func recover(_ configuration: Configuration) async -> Outcome {
    let installed = configuration.app
    // Only a build that names its signature installs updates; without one, no copy can be trusted to put back.
    guard let signer = configuration.updateSource?.signer else { return .start(.restore) }
    do throws(UpdateFailure) {
      let restored = try await UpdateRecovery.recover(at: installed) { await signer.isSigned($0) }
      guard restored else { return .start(nil) }
      do throws(UpdateFailure) {
        try await HandoffLaunch.open(installed, signer: signer)
      } catch {
        // This copy's own files went with the install: it never runs on, and opening Echo again opens the restored one.
        Log.updates.notice("The restored copy didn't reopen: \(String(describing: error), privacy: .public)")
      }
      return .quit
    } catch .busy {
      // Another install, or another account tidying up, holds the folder: a live install settles it, else the next
      // launch does.
      return .start(nil)
    } catch {
      Log.updates.notice("An unfinished update couldn't be recovered: \(String(describing: error), privacy: .public)")
      return .start(error)
    }
  }

  /// Removes what earlier updates left and no longer need, beside the installed app and in the temporary folder, after
  /// startup.
  ///
  /// - Parameter configuration: This copy's settings.
  static func tidy(_ configuration: Configuration) async {
    guard configuration.updateSource != nil else { return }
    await UpdateLeftovers.sweep(beside: configuration.app)
    await UpdateLeftovers.sweepImages(in: FileManager.default.temporaryDirectory)
  }

  /// A copy that finished an update, now started, says it is ready.
  ///
  /// - Parameter handshake: The update's handshake, which it registered with.
  /// - Returns: Whether it goes on; one whose update gave up on it meanwhile quits.
  static func confirm(_ handshake: UpdateHandshake) -> Bool {
    do throws(UpdateFailure) {
      try handshake.confirm(pid: ProcessInfo.processInfo.processIdentifier)
      return true
    } catch {
      Log.updates.notice("This copy's update was withdrawn: \(String(describing: error), privacy: .public)")
      return false
    }
  }
}
