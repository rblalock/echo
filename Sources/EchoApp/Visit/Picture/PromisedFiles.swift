import AppKit
import EchoViewer
import EchoWire
import Synchronization

/// The promises of one drag out of the picture, one for each item at its top, kept as ``PromiseKeeping`` says: the
/// first a place asks to have kept starts the fetch, and each is kept once what came is whole, by moving its item to
/// the place it was given, never over anything there. An item no place asked for stays in the visit's folder, which
/// goes with the visit. AppKit asks for names on the main thread, and has promises kept on the queue given it.
nonisolated final class PromisedFiles: NSObject, NSFilePromiseProviderDelegate, Sendable {
  private typealias Done = @Sendable (Error?) -> Void

  /// The drag.
  let drag: DragOffered
  private let start: @Sendable (DragDelivery) -> Void
  private let queue = OperationQueue()
  private let keeping = Mutex(PromiseKeeping<Done>())

  /// Creates the drag's promises, none asked for yet.
  ///
  /// - Parameters:
  ///   - drag: The drag the shared Mac offered.
  ///   - start: Starts the fetch, handing it where what comes goes.
  init(_ drag: DragOffered, start: @escaping @Sendable (DragDelivery) -> Void) {
    self.drag = drag
    self.start = start
  }

  /// Makes a provider for each item, in the drag's order, of a type AppKit takes.
  ///
  /// - Returns: The providers.
  func makeProviders() -> [NSFilePromiseProvider] {
    drag.items
      .enumerated()
      .map { index, item in
        let provider = NSFilePromiseProvider(fileType: PromiseType.identifier(for: item), delegate: self)
        provider.userInfo = index
        return provider
      }
  }

  func filePromiseProvider(_ provider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
    guard let index = item(of: provider) else {
      return ""
    }
    return drag.items[index].name
  }

  func filePromiseProvider(
    _ provider: NSFilePromiseProvider,
    writePromiseTo url: URL,
    completionHandler: @escaping @Sendable (Error?) -> Void
  ) {
    guard let index = item(of: provider) else {
      completionHandler(CocoaError(.fileWriteUnknown))
      return
    }
    switch keeping.withLock({ $0.ask(index, at: url, handler: completionHandler) }) {
    case .wait(let starts):
      // Held strongly by the fetch until it ends, as AppKit holds a promise's delegate weakly.
      if starts {
        start(DragDelivery(deliver: { self.deliver($0) }, failed: { self.fail() }))
      }
    case .keep(let item):
      completionHandler(Self.move(item, to: url) ? nil : CocoaError(.fileWriteFileExists))
    case .fail:
      completionHandler(CocoaError(.fileWriteUnknown))
    }
  }

  func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
    queue
  }

  // What came, whole: each promise asked for is kept now, and one asked for later as it is asked. The name of the
  // folder the first went to, or nil when none could go where it was asked.
  private func deliver(_ arrived: [URL]) -> String? {
    var placed: URL?
    for promise in keeping.withLock({ $0.arrive(arrived) }) {
      let moved = promise.item.map { Self.move($0, to: promise.place) } ?? false
      if moved, placed == nil {
        placed = promise.place
      }
      promise.handler(moved ? nil : CocoaError(.fileWriteFileExists))
    }
    guard let folder = placed?.deletingLastPathComponent() else {
      return nil
    }
    return FileManager.default.displayName(atPath: folder.path(percentEncoded: false))
  }

  // The fetch ended without what came: every promise asked for fails, now or as it is asked.
  private func fail() {
    for done in keeping.withLock({ $0.fail() }) {
      done(CocoaError(.fileWriteUnknown))
    }
  }

  private func item(of provider: NSFilePromiseProvider) -> Int? {
    guard let index = provider.userInfo as? Int, drag.items.indices.contains(index) else {
      return nil
    }
    return index
  }

  // Moves an item whole to where a place asked, never over anything there.
  private static func move(_ item: URL, to place: URL) -> Bool {
    (try? FileManager.default.moveItem(at: item, to: place)) != nil
  }
}
