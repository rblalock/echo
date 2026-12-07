import Foundation

/// What a launch does about updates: a copy opened to finish an update says it is launching, and quits if the update
/// gave up on it; an update the last copy left unfinished is finished or undone before startup; and once started, a
/// copy that finished an update says it is ready, which hands sharing to it.
enum UpdateLaunch {
  /// What comes after recovery.
  enum Outcome: Equatable {
    /// Start this copy, with what recovery couldn't do, if anything, for the card to say.
    case start(UpdateFailure?)
    /// The previous version was put back and opened in this copy's place: quit.
    case quit
  }

  /// A copy opened to finish an update registers as launching.
  ///
  /// - Parameter configuration: This copy's settings, with the update it finishes, if any.
  /// - Returns: Whether it goes on; one whose update gave up on it, or isn't the one under way, quits.
  static func register(_ configuration: Configuration) -> Bool {
    guard let id = configuration.updateLaunchID else { return true }
    do throws(UpdateFailure) {
      try handshake(id, at: configuration.app)
        .register(pid: ProcessInfo.processInfo.processIdentifier)
      return true
    } catch {
      Log.updates.notice("This copy's update launch was refused: \(String(describing: error), privacy: .public)")
      return false
    }
  }

  /// Whether an update was left unfinished at this copy's location, so startup waits for ``recover(_:)``.
  static func isUnfinished(_ configuration: Configuration) -> Bool {
    FileManager.default.fileExists(atPath: UpdateFiles.pending(for: configuration.app).path)
  }

  /// Finishes or undoes an update left unfinished, checking both copies' signatures first.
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
        return .quit
      } catch {
        Log.updates.notice("The restored copy didn't reopen: \(String(describing: error), privacy: .public)")
        return .start(.changed)
      }
    } catch {
      Log.updates.notice("An unfinished update couldn't be recovered: \(String(describing: error), privacy: .public)")
      return .start(error)
    }
  }

  /// Removes what earlier updates left beside the installed app and no longer need, after startup.
  ///
  /// - Parameter configuration: This copy's settings.
  static func tidy(_ configuration: Configuration) async {
    guard configuration.updateSource != nil else { return }
    await UpdateLeftovers.sweep(beside: configuration.app)
    await UpdateLeftovers.sweepImages(in: FileManager.default.temporaryDirectory)
  }

  /// A copy that finished an update, now started, says it is ready.
  ///
  /// - Parameter configuration: This copy's settings, with the update it finishes, if any.
  /// - Returns: Whether it goes on; one whose update gave up on it meanwhile quits.
  static func confirm(_ configuration: Configuration) -> Bool {
    guard let id = configuration.updateLaunchID else { return true }
    do throws(UpdateFailure) {
      try handshake(id, at: configuration.app)
        .confirm(pid: ProcessInfo.processInfo.processIdentifier)
      return true
    } catch {
      Log.updates.notice("This copy's update was withdrawn: \(String(describing: error), privacy: .public)")
      return false
    }
  }

  // The handshake of the update under way, when it is the one with this identifier.
  private static func handshake(_ id: UUID, at installed: URL) throws(UpdateFailure) -> UpdateHandshake {
    guard let transaction = try UpdateTransaction.load(at: installed), transaction.id == id else {
      throw .launch
    }
    return transaction.handshake
  }
}
