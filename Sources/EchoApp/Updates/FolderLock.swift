import Darwin
import Foundation

/// An exclusive lock on a folder, held until released or dropped, and let go by the system if Echo ends: on the folder
/// holding the installed app, which the install script Echo's site serves takes too, so one install at a time
/// publishes, swaps and retires there and recovery leaves a live one alone; and on a disk image's private folder while
/// it is this copy's.
nonisolated final class FolderLock: Sendable {
  private let handle: FileHandle

  /// Takes the lock on `folder`, without waiting.
  ///
  /// - Parameter folder: The folder.
  /// - Throws: ``UpdateFailure/busy`` when another holds it, ``UpdateFailure/location`` when the folder can't be
  ///   opened.
  init(on folder: URL) throws(UpdateFailure) {
    // Unsafe: open reads the path only during the call. FileHandle owns the returned descriptor.
    let descriptor = unsafe open(folder.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
    guard descriptor >= 0 else { throw .location }
    handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw .busy }
  }

  /// Takes the lock on the folder holding `installed`, without waiting.
  ///
  /// - Parameter installed: The installed app.
  /// - Throws: ``UpdateFailure/busy`` when another install holds it, ``UpdateFailure/location`` when the folder
  ///   can't be opened.
  convenience init(for installed: URL) throws(UpdateFailure) {
    try self.init(on: installed.deletingLastPathComponent())
  }

  /// Lets go of the lock.
  func release() {
    try? handle.close()
  }
}
