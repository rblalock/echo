import Darwin
import Foundation

/// The lock on the folder holding the installed app, which Echo's install script takes too: one install at a time
/// publishes, swaps and retires there, and recovery waits for a live one. Held until released or dropped.
nonisolated final class FolderLock: Sendable {
  private let handle: FileHandle

  /// Takes the lock on the folder holding `installed`, without waiting.
  ///
  /// - Parameter installed: The installed app.
  /// - Throws: ``UpdateFailure/changed`` when another install holds it, ``UpdateFailure/location`` when the folder
  ///   can't be opened.
  init(for installed: URL) throws(UpdateFailure) {
    let parent = installed.deletingLastPathComponent()
    // Unsafe: open reads the path only during the call. FileHandle owns the returned descriptor.
    let descriptor = unsafe open(parent.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
    guard descriptor >= 0 else { throw .location }
    handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw .changed }
  }

  /// Lets go of the lock.
  func release() {
    try? handle.close()
  }
}
