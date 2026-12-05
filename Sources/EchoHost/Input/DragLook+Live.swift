import AppKit

extension DragLook {
  // A promised file on a pasteboard: the type `NSFilePromiseProvider` gives each promise it writes.
  private static let promised = NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-content-type")

  /// The system's drag pasteboard, which every app may read without asking. It holds the last drag until another
  /// begins, so only its change count since a press tells a drag begun under that press. Reading it took 1 µs for the
  /// count and 3 to 6 ms for the items, measured on macOS 27.
  static let live = DragLook(
    count: { await MainActor.run { NSPasteboard(name: .drag).changeCount } },
    named: { await MainActor.run { named(on: NSPasteboard(name: .drag)) } }
  )

  @MainActor
  private static func named(on pasteboard: NSPasteboard) -> Named {
    let count = pasteboard.changeCount
    let items = pasteboard.pasteboardItems ?? []
    let promises = items.filter { $0.types.contains(promised) }
      .count
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    let files = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    return Named(count: count, files: files, promises: promises)
  }
}
