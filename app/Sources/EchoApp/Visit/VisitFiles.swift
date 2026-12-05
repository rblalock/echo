import AppKit
import EchoLink
import EchoUI
import EchoViewer

/// A visit's files: those dropped on its picture and those it pastes, sent on each of its sessions' links in turn, and
/// how each transfer goes, shown as it moves on. Made fresh for each visit, so nothing of one reaches the next.
@MainActor
final class VisitFiles {
  // Each drop goes one way: as files here, or as promises an app keeps until it hands them over.
  private enum Dropped {
    case files([URL])
    case promised([NSFilePromiseReceiver])
  }

  /// The visit's transfers, which each of its sessions sends on.
  let transfers: Transfers
  /// Whether files are being dragged over the picture now.
  private(set) var dragging = false
  /// The first promised file's name, while an app still hands over the files dropped from it.
  private(set) var getting: String?
  /// The transfer under way, or how the last one ended, for a moment.
  private(set) var transfer: TransferReport?
  /// Whether the sidebar or the switch prompt is over the picture, or the window is changing Space, when nothing
  /// dragged there is the picture's.
  var covered = false
  /// The visit's input, with which a paste that never landed goes again.
  weak var input: ViewerInput?

  private let takesDrops: () -> Bool
  private let changed: () -> Void
  private var following: Task<Void, Never>?
  private var endShown: Task<Void, Never>?
  private var ended = false

  /// Creates the visit's files and follows its transfers.
  ///
  /// - Parameters:
  ///   - takesDrops: Whether the picture takes files now, as while controlling it.
  ///   - changed: Called whenever what the window shows of them changed.
  init(takesDrops: @escaping () -> Bool, changed: @escaping () -> Void) {
    let (reports, report) = AsyncStream<TransferReport>.makeStream()
    transfers = Transfers { report.yield($0) }
    self.takesDrops = takesDrops
    self.changed = changed
    // Unstructured: follows the visit's transfers in order; cancelled as the visit ends.
    following = Task { [weak self] in
      for await shown in reports {
        self?.transferred(shown)
      }
    }
  }

  /// Files or a picture copied here, sent as a paste on `transfers`.
  ///
  /// - Parameters:
  ///   - copy: What was copied.
  ///   - transfers: The visit's transfers.
  /// - Returns: How the paste went.
  static func paste(_ copy: ClipboardCopy, on transfers: Transfers) async -> PasteHold.Step {
    switch copy {
    case .files(let files): await transfers.paste(files)
    case .picture(let picture): await transfers.paste(picture: picture, named: ViewerWords.pastedPicture)
    case .text, .notAllowed: .missed
    }
  }

  /// Files dragged over the picture light its edge while they would go there, and the note says so or why not. While
  /// something covers the picture, nothing dragged there is the picture's.
  ///
  /// - Parameter over: Whether files are over the picture.
  /// - Returns: Whether they would go there if let go now.
  @discardableResult
  func drag(over: Bool) -> Bool {
    let over = over && !covered
    if dragging != over {
      dragging = over
      changed()
    }
    return over && takesDrops()
  }

  /// Files let go on the picture go to the other Mac, only while it takes them: promised ones once the app that
  /// promised them hands them over, and only if it still takes them then.
  ///
  /// - Parameters:
  ///   - pasteboard: The drag's pasteboard.
  ///   - x: Where they were let go across the other Mac's display.
  ///   - y: Where they were let go down it.
  func drop(_ pasteboard: NSPasteboard, x: UInt16, y: UInt16) {
    drag(over: false)
    guard !covered, takesDrops() else {
      return
    }
    let files = DropReader.files(on: pasteboard)
    let dropped: Dropped = files.isEmpty ? .promised(DropReader.promises(on: pasteboard)) : .files(files)
    switch dropped {
    case .files(let files):
      transfers.add(FileDrop(files: files, x: x, y: y))
    case .promised(let promises) where !promises.isEmpty:
      receive(promises, x: x, y: y)
    case .promised:
      break
    }
  }

  /// Cancels the transfer under way.
  func cancel() {
    transfers.cancel()
  }

  /// The visit ended: nothing more of its transfers shows, and files still being handed over are let go.
  func end() {
    ended = true
    following?.cancel()
    endShown?.cancel()
  }

  // Waits for the app to hand the files over, then sends them, unless the visit ended or the picture stopped taking
  // them meanwhile, as when control was given back; then the copies go at once.
  private func receive(_ promises: [NSFilePromiseReceiver], x: UInt16, y: UInt16) {
    let name = promises.first?.fileNames.first ?? ""
    getting = name
    changed()
    // Unstructured: ends on its own, within the reader's patience.
    Task { [weak self] in
      let received = await DropReader.receive(promises)
      guard let self, !self.ended else {
        if let received {
          try? FileManager.default.removeItem(at: received.folder)
        }
        return
      }
      self.getting = nil
      guard let received else {
        self.transferred(TransferReport(name: name, count: promises.count, stage: .ended(.failed(.couldntRead))))
        return
      }
      guard !self.covered, self.takesDrops() else {
        try? FileManager.default.removeItem(at: received.folder)
        self.changed()
        return
      }
      self.transfers.add(
        FileDrop(files: received.files, x: x, y: y) {
          try? FileManager.default.removeItem(at: received.folder)
        }
      )
      self.changed()
    }
  }

  // A transfer moved on: shown as it goes, and how it ended for a few seconds, unless another begins. A paste that
  // never reached the other Mac's clipboard, in time or late, goes again with the next ⌘V when it may land then. One
  // that landed late with a ⌘V waiting for it is pasted by that ⌘V, and shows nothing, as one in time.
  private func transferred(_ report: TransferReport) {
    transfer = report
    endShown?.cancel()
    if case .ended = report.stage, report.hold?.goesAgain == true {
      input?.again()
    }
    if case .ended(let end) = report.stage, report.hold?.isLate == true, input?.latePasteEnded(end) == true {
      transfer = nil
      changed()
      return
    }
    if case .ended = report.stage {
      // Unstructured: clears how the transfer ended after a moment; cancelled by the next report or the visit's end.
      endShown = Task { [weak self] in
        guard (try? await Task.sleep(for: Motion.passingNote)) != nil, let self else {
          return
        }
        self.transfer = nil
        self.changed()
      }
    }
    changed()
  }
}
