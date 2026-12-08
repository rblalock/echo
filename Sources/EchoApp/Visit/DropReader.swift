import AppKit

/// What was dropped on the picture, as files on this Mac: file URLs as they are, and promised files, as Photos and Mail
/// hand over what is dragged from them, received into a folder of Echo's own in the temporary folder, which goes once
/// they are sent. Only what was dropped is read, and only at the drop.
enum DropReader {
  // How long an app has to hand over what it promised: Photos can take seconds to export.
  private static let patience = Duration.seconds(60)

  /// The file URLs on a dragging pasteboard.
  ///
  /// - Parameter pasteboard: The pasteboard.
  /// - Returns: The files and folders.
  static func files(on pasteboard: NSPasteboard) -> [URL] {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    return pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
  }

  /// The promises on a dragging pasteboard.
  ///
  /// - Parameter pasteboard: The pasteboard.
  /// - Returns: The promises.
  static func promises(on pasteboard: NSPasteboard) -> [NSFilePromiseReceiver] {
    pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
  }

  /// Receives promised files into a new folder of Echo's own.
  ///
  /// - Parameter promises: The promises.
  /// - Returns: The files that came, the folder to remove once they are sent, and how many promised never came; nil
  ///   when none came.
  static func receive(_ promises: [NSFilePromiseReceiver]) async -> (files: [URL], folder: URL, missed: Int)? {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "Echo Promised", directoryHint: .isDirectory)
      .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else {
      return nil
    }
    let (results, result) = AsyncStream<URL?>.makeStream()
    let queue = OperationQueue()
    for promise in promises {
      promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { @Sendable url, error in
        result.yield(error == nil ? url : nil)
      }
    }
    // Unstructured: ends the wait if an app never hands over what it promised; cancelled once everything came.
    let patience = Task {
      try? await Task.sleep(for: Self.patience)
      result.finish()
    }
    // A promise names its files only once they are asked for, and an older one may name several, so they are counted
    // as they come.
    let (files, missed) = await gather(results) {
      promises.reduce(0) { $0 + max(1, $1.fileNames.count) }
    }
    patience.cancel()
    guard !files.isEmpty else {
      try? FileManager.default.removeItem(at: folder)
      return nil
    }
    return (files, folder, missed)
  }

  /// Collects what an app hands over, each file or a failure, until as many came as it promised by then, or the
  /// results end.
  ///
  /// - Parameters:
  ///   - results: Each file handed over, or nil for one that failed.
  ///   - promised: How many files were promised, as known so far.
  /// - Returns: The files, and how many promised never came.
  static func gather(_ results: AsyncStream<URL?>, promised: () -> Int) async -> (files: [URL], missed: Int) {
    var files: [URL] = []
    var heard = 0
    for await url in results {
      heard += 1
      if let url {
        files.append(url)
      }
      if heard >= promised() {
        break
      }
    }
    return (files, max(0, promised() - files.count))
  }
}
