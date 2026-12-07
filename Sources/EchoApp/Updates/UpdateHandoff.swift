import Foundation

/// The install: the staged copy checked once more and swapped in under the folder lock, the new version opened
/// (``HandoffLaunch``), and the previous one put back when it doesn't take over.
enum UpdateHandoff {
  /// Swaps the staged copy in under the folder lock, opens it, and puts the previous Echo back if it doesn't open.
  /// Cancelled, as by Quit, it gives up as it would on a launch that failed.
  ///
  /// - Parameters:
  ///   - staged: The verified copy beside the installed app.
  ///   - checks: What is checked under the lock before the swap.
  ///   - launch: Opens the swapped-in copy, throwing when it doesn't open and acknowledge in time.
  /// - Throws: Why the update didn't install. The previous Echo is in place, unless it is ``UpdateFailure/restore``;
  ///   no new copy runs, unless it is ``UpdateFailure/unstopped``. The staged copy is kept only when the failure
  ///   ``UpdateFailure/keepsStaged``.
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
      if !error.keepsStaged { staged.discard() }
      throw error
    }
    defer { lock.release() }
    do throws(UpdateFailure) {
      // The copy installed must still be the one this copy staged against, and the very code running here.
      guard (try? AppVersion.read(at: staged.installed).build) == staged.previousBuild,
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
      // The new copy may still run from the installed app: it stays there, settled once that copy is gone, or by the
      // next launch.
      throw .unstopped
    } catch {
      _ = try transaction.restore()
      await transaction.retire()
      throw error
    }
    // The replacement owns sharing once it is ready.
    await transaction.retire(keepingFiles: true)
  }
}
