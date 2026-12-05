import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Foundation

/// Files or a picture copied on the other Mac, on the card: waiting for Bring when they are over what comes by itself,
/// coming, then how they came.
extension ViewerPresenter {
  /// What the card says of a fetch.
  ///
  /// - Parameters:
  ///   - report: Where it has got to.
  ///   - name: The other Mac's name.
  ///   - control: Whether the other Mac lets this one control it, which says why it refused.
  /// - Returns: The card.
  static func fetch(_ report: FetchReport, from name: String, control: ControlLeave) -> TransferState {
    let picture = report.purpose == .pastedPicture
    let size = ByteCountFormatter.string(fromByteCount: Int64(clamping: report.bytes), countStyle: .file)
    switch report.stage {
    case .asking:
      return TransferState(
        line: ViewerWords.offeredSize(report.name, items: report.items, size: size, on: name),
        detail: ViewerWords.tooBigToBringAlong,
        action: ViewerWords.bring,
        cancel: ViewerWords.cancelTransfer,
        mark: .offered
      )
    case .tooBig:
      return problem(ViewerWords.pictureTooBigToBring)
    case .leftOffClipboard:
      return problem(ViewerWords.copiedHereMeanwhile(report.name))
    case .getting(let taken, let total):
      let share = total == 0 ? 1 : Double(taken) / Double(total)
      let whole = share * Double(percentScale)
      return TransferState(
        line: ViewerWords.gettingFrom(report.name, items: report.items, picture: picture, from: name),
        progress: share,
        percent: ViewerWords.percent(Int(whole.rounded(.down))),
        cancel: report.isCancellable ? ViewerWords.cancelTransfer : nil,
        mark: .going
      )
    case .ended(let end):
      return ended(end, report, from: name, size: size, control: control)
    }
  }

  private static func ended(
    _ end: FileEnd,
    _ report: FetchReport,
    from name: String,
    size: String,
    control: ControlLeave
  ) -> TransferState {
    let file = report.name
    switch end {
    case .landed(let landing) where landing.outcome == .shown:
      return TransferState(
        line: ViewerWords.shownInFinder,
        detail: ViewerWords.copiedHereMeanwhile(file),
        mark: .problem
      )
    case .landed:
      return TransferState(line: ViewerWords.copiedFrom(name), mark: .done)
    case .refused(let refusal):
      return problem(refused(refusal, report, from: name, size: size, control: control))
    case .failed(let failure):
      return problem(failed(failure, file: file, from: name))
    case .dropped:
      return problem(ViewerWords.droppedNotBrought(file))
    case .notOpened:
      return problem(ViewerWords.didntAnswer(name, file))
    }
  }

  private static func problem(_ line: String) -> TransferState {
    TransferState(line: line, mark: .problem)
  }

  private static func refused(
    _ refusal: FileRefusal,
    _ report: FetchReport,
    from name: String,
    size: String,
    control: ControlLeave
  ) -> String {
    switch refusal {
    case .notAllowed where control == .needsAccessibility: ViewerWords.needsAccessibility(name)
    case .notAllowed: ViewerWords.watchOnly(name)
    case .locked: ViewerWords.lockedThereCopy(name)
    case .gone: ViewerWords.copyReplaced(name)
    case .noRoom: ViewerWords.noRoomHere(for: size)
    case .cantUseFolder, .tooManyItems: ViewerWords.couldntSave(report.name)
    }
  }

  private static func failed(_ failure: FileFailure, file: String, from name: String) -> String {
    switch failure {
    case .cancelled: ViewerWords.fetchCancelled
    case .couldntRead: ViewerWords.couldntReadThere(name, file)
    case .couldntWrite, .noRoom: ViewerWords.couldntSave(file)
    case .badEntry: ViewerWords.notBrought(file, name)
    }
  }
}
