import Darwin
import Foundation

/// Calls back whenever an entry is added to a folder, removed or renamed in it, until stopped or let go: how the old
/// copy hears the new one write that it is ready, without reading the folder over and over.
nonisolated final class FolderWatch: Sendable {
  private let source: any DispatchSourceFileSystemObject

  /// Starts watching `folder`.
  ///
  /// - Parameters:
  ///   - folder: The folder.
  ///   - changed: Called on each change, on no particular thread.
  init?(_ folder: URL, changed: @escaping @Sendable () -> Void) {
    // Unsafe: open reads the path only during the call; the source's cancel handler closes the descriptor.
    let descriptor = unsafe open(folder.path, O_EVTONLY | O_CLOEXEC)
    guard descriptor >= 0 else { return nil }
    source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .global())
    source.setEventHandler(handler: changed)
    source.setCancelHandler { close(descriptor) }
    source.activate()
  }

  deinit {
    source.cancel()
  }

  /// Stops watching.
  func stop() {
    source.cancel()
  }
}
