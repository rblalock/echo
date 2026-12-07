import Darwin
import Foundation

/// An install under way, published by a rename before the swap: the pending folder beside the app holds its journal,
/// the previous copy once swapped out, and the handshake with the new copy. Recovery tells the two copies apart by
/// inode, so a manual install after a crash is never overwritten. The parent folder's lock covers publishing,
/// exchanging and retiring.
nonisolated struct UpdateTransaction: Sendable {
  private struct Record: Codable {
    let id: UUID
    let original: UInt64
    let replacement: UInt64
  }

  /// The install's identifier, which the new copy is opened with.
  var id: UUID { record.id }
  /// The installed app.
  let installed: URL
  /// The install's pending folder.
  var folder: URL { UpdateFiles.pending(for: installed) }
  /// The copy not installed: the staged one before the swap, the previous one after it.
  var backup: URL { folder.appending(path: UpdateFiles.app, directoryHint: .isDirectory) }
  /// How the new copy and this one agree that it took over.
  var handshake: UpdateHandshake { UpdateHandshake(id: id, folder: folder) }
  private let record: Record

  /// Publishes the install: its journal is written into the staged folder, which then becomes the pending folder.
  ///
  /// - Parameter staged: The verified copy beside the installed app.
  /// - Returns: The install.
  /// - Throws: ``UpdateFailure/unfinished`` when another install's pending folder is still there,
  ///   ``UpdateFailure/restore`` when either copy can't be told apart by its inode, ``UpdateFailure/save`` when the
  ///   journal can't be written or published.
  static func begin(_ staged: StagedUpdate) throws(UpdateFailure) -> Self {
    let folder = UpdateFiles.pending(for: staged.installed)
    guard !FileManager.default.fileExists(atPath: folder.path) else {
      Log.updates.notice("An earlier install's folder is still beside Echo")
      throw .unfinished
    }
    let record = Record(id: UUID(), original: try inode(staged.installed), replacement: try inode(staged.candidate))
    do {
      try JSONEncoder()
        .encode(record)
        .write(to: staged.folder.appending(path: UpdateFiles.journal), options: .atomic)
      // moveItem fails if a prior transaction still owns the destination.
      try FileManager.default.moveItem(at: staged.folder, to: folder)
      return Self(installed: staged.installed, record: record)
    } catch { throw .save }
  }

  /// The install left at `installed`, if its journal can be read: a missing or damaged one leaves the previous copy's
  /// identity unknown. A pending folder not this account's own, with other permissions, is never trusted.
  ///
  /// - Parameter installed: The installed app.
  /// - Returns: The install, or nil when its journal is missing or damaged.
  /// - Throws: ``UpdateFailure/restore`` when the folder isn't trusted or can't be read.
  static func load(at installed: URL) throws(UpdateFailure) -> Self? {
    let folder = UpdateFiles.pending(for: installed)
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: folder.path),
      attributes[.type] as? FileAttributeType == .typeDirectory,
      (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == geteuid(),
      (attributes[.posixPermissions] as? NSNumber)?.intValue == UpdateFiles.privateMode
    else { throw .restore }
    do {
      let data = try Data(contentsOf: folder.appending(path: UpdateFiles.journal))
      let record = try JSONDecoder()
        .decode(Record.self, from: data)
      guard record.original != record.replacement else { return nil }
      return Self(installed: installed, record: record)
    } catch is DecodingError {
      return nil
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return nil
    } catch { throw .restore }
  }

  private init(installed: URL, record: Record) {
    self.installed = installed
    self.record = record
  }

  /// Swaps the installed app and the backup in one step, so the installed path always holds a whole copy.
  ///
  /// - Throws: ``UpdateFailure/location`` when the swap fails, which leaves both in place.
  func exchange() throws(UpdateFailure) {
    // Unsafe: both paths live through this synchronous swap of two existing directory entries.
    guard unsafe renamex_np(backup.path, installed.path, UInt32(RENAME_SWAP)) == 0 else { throw .location }
  }

  private static func inode(_ url: URL) throws(UpdateFailure) -> UInt64 {
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
      attributes[.type] as? FileAttributeType == .typeDirectory,
      let number = attributes[.systemFileNumber] as? NSNumber
    else { throw .restore }
    return number.uint64Value
  }

  /// Whether the installed app is neither copy the journal names: someone installed Echo by hand since.
  func wasReinstalled() throws(UpdateFailure) -> Bool {
    let current = try Self.inode(installed)
    return current != record.original && current != record.replacement
  }

  /// Puts the previous copy back, if it was swapped out.
  ///
  /// - Returns: True when it was put back, and a running replacement must reopen it.
  func restore() throws(UpdateFailure) -> Bool {
    guard try exchanged() else { return false }
    do { try exchange() } catch { throw .restore }
    return true
  }

  /// Whether the swap happened: the replacement installed and the previous copy in the pending folder.
  ///
  /// - Throws: ``UpdateFailure/restore`` when the two are neither way round.
  func exchanged() throws(UpdateFailure) -> Bool {
    let disk = try Self.inode(installed)
    let backup = try Self.inode(backup)
    if disk == record.original && backup == record.replacement { return false }
    guard disk == record.replacement, backup == record.original else { throw .restore }
    return true
  }

  /// Moves the pending folder aside, kept, so a new install can begin: for a journal that no longer describes the
  /// copies, whose backup may be the only one.
  ///
  /// - Returns: Where it went.
  static func setAside(at installed: URL) throws(UpdateFailure) -> URL {
    let kept = UpdateFiles.setAside(beside: installed)
    do { try FileManager.default.moveItem(at: UpdateFiles.pending(for: installed), to: kept) } catch { throw .restore }
    return kept
  }

  /// Ends the install: the pending folder is moved aside, under the caller's lock, then removed off the main thread.
  /// One that can't be moved stays, and the next install finds it ``UpdateFailure/unfinished`` until a launch settles
  /// it; one moved aside but not removed is the leftover sweep's.
  ///
  /// - Parameter keepingFiles: Leaves the removal to the next launch's sweep, as the copy handing over does: the
  ///   previous version in the folder is the code it still runs until it quits.
  func retire(keepingFiles: Bool = false) async {
    let retired = UpdateFiles.retired(beside: installed)
    do {
      try FileManager.default.moveItem(at: folder, to: retired)
    } catch {
      Log.updates.error("An install's folder stayed: \(String(describing: error), privacy: .public)")
      return
    }
    if !keepingFiles {
      await Self.remove(retired)
    }
  }

  // Removing a whole copy of Echo takes a while: never on the main thread.
  @concurrent private static func remove(_ retired: URL) async {
    do {
      try FileManager.default.removeItem(at: retired)
    } catch {
      Log.updates.notice("An install's folder is left to sweep: \(String(describing: error), privacy: .public)")
    }
  }
}
