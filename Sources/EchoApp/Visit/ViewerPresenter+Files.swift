import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Foundation

/// A visit's files: the lit edge and its note while files are dragged over the picture, and the card while they go and
/// for a moment after; for a paste, only once its ⌘V stopped waiting for it, and not at all when it was pasted in time.
/// The one card shows whichever of a transfer and a fetch began last.
extension ViewerPresenter {
  /// Whether files dragged over the picture would go: only while controlling a picture the other Mac shows, as a
  /// click would, whether or not the window is in front, as a drag is the person's own act.
  ///
  /// - Parameter chrome: What the window shows.
  /// - Returns: Whether a drop is taken.
  static func takesDrops(_ chrome: ViewerChromeState) -> Bool {
    chrome.mode == .controlling && chrome.hasPicture && chrome.reconnecting == nil && chrome.message == nil
  }

  /// The chrome with the visit's files drawn in.
  ///
  /// - Parameters:
  ///   - chrome: The chrome without them.
  ///   - dragging: Whether files are being dragged over the picture.
  ///   - getting: The first promised file's name while an app still hands them over.
  ///   - transfer: The transfer under way, or how the last one ended while that shows.
  ///   - fetch: The offer or fetch shown, or how the last one ended while that shows.
  ///   - fetchFirst: Whether the fetch began after the transfer.
  ///   - control: Whether the other Mac lets this one control it.
  /// - Returns: The chrome.
  static func files(
    _ chrome: ViewerChromeState,
    dragging: Bool,
    getting: String?,
    transfer: TransferReport?,
    fetch: FetchReport?,
    fetchFirst: Bool,
    control: ControlLeave
  ) -> ViewerChromeState {
    var state = chrome
    if dragging, state.hasPicture, state.message == nil {
      let takes = takesDrops(chrome)
      state.dropping = takes
      state.note = takes ? ViewerWords.dropHere(chrome.name) : refusal(chrome.name, control)
    }
    guard state.message == nil else {
      return state
    }
    if let getting {
      state.transfer = CornerCardState(line: ViewerWords.getting(getting), mark: .going)
    } else if let fetch, showsFetch(transfer: transfer, fetch: fetch, fetchFirst: fetchFirst) {
      state.transfer = Self.fetch(fetch, from: chrome.name, control: control)
    } else if let transfer, shows(transfer) {
      state.transfer = Self.transfer(transfer, to: chrome.name, control: control)
    }
    return state
  }

  /// Whether the one card shows the fetch rather than the transfer: the one that began last, or the fetch when the
  /// transfer shows nothing.
  ///
  /// - Parameters:
  ///   - transfer: The transfer under way, or how the last one ended while that shows.
  ///   - fetch: The offer or fetch shown, or how the last one ended while that shows.
  ///   - fetchFirst: Whether the fetch began after the transfer.
  /// - Returns: Whether the fetch shows.
  static func showsFetch(transfer: TransferReport?, fetch: FetchReport?, fetchFirst: Bool) -> Bool {
    guard fetch != nil else {
      return false
    }
    return fetchFirst || !(transfer.map(shows) ?? false)
  }

  /// Whether a transfer shows its card: a paste not while its ⌘V waits for it, as the paste itself shows how it went,
  /// nor once it was pasted in time.
  ///
  /// - Parameter report: Where the transfer has got to.
  /// - Returns: Whether the card shows.
  static func shows(_ report: TransferReport) -> Bool {
    guard let hold = report.hold else {
      return true
    }
    guard !hold.isHolding else {
      return false
    }
    if case .ended(.landed) = report.stage {
      return hold.isLate
    }
    return true
  }

  /// What the card says of a transfer.
  ///
  /// - Parameters:
  ///   - report: Where it has got to.
  ///   - name: The other Mac's name.
  ///   - control: Whether the other Mac lets this one control it, which says why it refused.
  /// - Returns: The card.
  static func transfer(_ report: TransferReport, to name: String, control: ControlLeave) -> CornerCardState {
    let waiting = report.waiting > 0 ? ViewerWords.moreAfter(report.waiting) : nil
    let cancel = report.isCancellable ? ViewerWords.cancelTransfer : nil
    switch report.stage {
    case .reading:
      return CornerCardState(
        line: ViewerWords.sending(report.name, count: report.count, to: name),
        detail: waiting,
        cancel: cancel,
        mark: .going
      )
    case .sending(let sent, let total):
      return going(
        ViewerWords.sending(report.name, count: report.count, to: name),
        sent,
        of: total,
        detail: waiting,
        cancel: cancel
      )
    case .paused(let sent, let total):
      return going(ViewerWords.waitingForConnection, sent, of: total, detail: waiting, cancel: cancel)
    case .ended(let end):
      return ended(end, report, to: name, control: control)
    }
  }

  /// A card for files on their way, or waiting where they stood: the line, and how far they have got.
  ///
  /// - Parameters:
  ///   - line: What it says.
  ///   - done: The bytes gone so far.
  ///   - total: The bytes of every file.
  ///   - detail: What it says below, if anything.
  ///   - cancel: The cancel button's title, if it may be cancelled.
  /// - Returns: The card.
  static func going(
    _ line: String,
    _ done: UInt64,
    of total: UInt64,
    detail: String? = nil,
    cancel: String?
  ) -> CornerCardState {
    let share = total == 0 ? 1 : Double(done) / Double(total)
    return CornerCardState(
      line: line,
      detail: detail,
      progress: share,
      percent: CornerCardWords.percent(of: share),
      widestPercent: CornerCardWords.widestPercent,
      cancel: cancel,
      mark: .going
    )
  }

  private static func ended(
    _ end: FileEnd,
    _ report: TransferReport,
    to name: String,
    control: ControlLeave
  ) -> CornerCardState {
    let file = report.name
    let count = report.count
    // What didn't go with the rest: items the app never handed over, and links out of a folder.
    let notes = [
      report.missed > 0 ? ViewerWords.missed(report.missed) : nil,
      report.linksLeftOut > 0 ? ViewerWords.linksLeftOut(report.linksLeftOut) : nil,
    ]
    .compactMap(\.self)
    let leftOut = notes.isEmpty ? nil : notes.joined(separator: " ")
    switch end {
    case .landed(let landing):
      let landed = landing.name.isEmpty ? file : landing.name
      switch landing.outcome {
      case .dropped:
        return CornerCardState(line: ViewerWords.dropped(landed, count: count, on: name), detail: leftOut, mark: .done)
      case .saved, .opened:
        return CornerCardState(line: ViewerWords.saved(landed, count: count, on: name), detail: leftOut, mark: .done)
      case .onClipboard:
        return CornerCardState(line: ViewerWords.copiedThere(name), detail: leftOut, mark: .done)
      case .shown:
        return CornerCardState(
          line: ViewerWords.shown(on: name),
          lineLimit: nil,
          detail: ViewerWords.keepShown(landed, count: count),
          mark: .problem
        )
      }
    case .refused(let refusal):
      guard report.purpose != .pastedPicture || refusal != .noRoom else {
        return problem(ViewerWords.pictureTooBig(name))
      }
      return problem(refused(refusal, bytes: report.bytes, name: name, control: control))
    case .failed(let failure):
      return problem(failed(failure, file: file, name: name))
    case .cut, .dropped:
      return problem(ViewerWords.linkDropped(file))
    case .notOpened:
      return problem(ViewerWords.notOpened(name, file))
    }
  }

  // A problem's line is shown whole: what went wrong and what to do is cut short nowhere.
  private static func problem(_ line: String) -> CornerCardState {
    CornerCardState(line: line, lineLimit: nil, mark: .problem)
  }

  private static func refused(_ refusal: FileRefusal, bytes: UInt64, name: String, control: ControlLeave) -> String {
    switch refusal {
    case .notAllowed: Self.refusal(name, control)
    case .locked: ViewerWords.lockedThere(name)
    case .noRoom:
      ViewerWords.noRoom(name, for: ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file))
    // Answers only a fetch: a sender takes it as a bad entry, so it never ends a drop.
    case .cantUseFolder, .gone: ViewerWords.cantTakeFiles(name)
    case .tooManyItems: ViewerWords.tooMany
    }
  }

  private static func failed(_ failure: FileFailure, file: String, name: String) -> String {
    switch failure {
    case .cancelled: ViewerWords.cancelled(name)
    case .couldntRead: ViewerWords.couldntRead(file)
    case .couldntWrite: ViewerWords.couldntWrite(name, file)
    case .noRoom: ViewerWords.couldntWrite(name, file)
    case .badEntry: ViewerWords.notSent(file, name)
    }
  }

  // Why a drop isn't taken: the person only watches, or the other Mac lets this one only watch, or can't be controlled
  // until Accessibility is on there.
  private static func refusal(_ name: String, _ control: ControlLeave) -> String {
    switch control {
    case .allowed: ViewerWords.takeControlToDrop
    case .watchOnly: ViewerWords.watchOnly(name)
    case .needsAccessibility: ViewerWords.needsAccessibility(name)
    }
  }
}
