import Foundation

/// An install a crash or a new copy that wouldn't stop left pending, settled: finished when the new copy took over,
/// undone otherwise.
enum UpdateRecovery {
  /// Finishes or undoes an install a crash cut short: an acknowledged one is kept, any other is undone, and a journal
  /// that no longer describes the two copies is set aside with both kept. A live installer owns recovery while it holds
  /// the folder lock; after a crash, the next launch owns it.
  ///
  /// - Parameters:
  ///   - installed: The installed app.
  ///   - verify: Whether a copy is Echo, signed by its developer.
  /// - Returns: Whether the previous copy was put back, so the running replacement must reopen it.
  /// - Throws: ``UpdateFailure/busy`` while another install holds the folder lock, ``UpdateFailure/restore`` when a
  ///   copy fails its check or the two can't be told apart or swapped back.
  static func recover(at installed: URL, verify: (URL) async -> Bool) async throws(UpdateFailure) -> Bool {
    let pending = UpdateFiles.pending(for: installed)
    guard FileManager.default.fileExists(atPath: pending.path) else { return false }
    let lock = try FolderLock(for: installed)
    defer { lock.release() }
    // The installer that held the lock may have finished, and retired the journal, since the look above.
    guard FileManager.default.fileExists(atPath: pending.path) else { return false }
    guard let transaction = try UpdateTransaction.load(at: installed), try !transaction.wasReinstalled() else {
      // The installation and journal no longer describe a known pair, as after Echo was installed by hand: both
      // copies are kept, whoever signed the one installed.
      _ = try UpdateTransaction.setAside(at: installed)
      return false
    }
    guard await verify(installed), await verify(transaction.backup) else { throw .restore }
    if transaction.handshake.acknowledged, try transaction.exchanged() {
      await transaction.retire()
      return false
    }
    let restored = try transaction.restore()
    await transaction.retire()
    return restored
  }
}
