import EchoUI

/// What the update card shows for each phase of a check, download or install.
enum UpdatePresenter {
  /// The card for `phase`.
  ///
  /// - Parameter phase: Where the update stands.
  /// - Returns: The card, or nil while nothing shows.
  static func card(_ phase: UpdatePhase) -> CornerCardState? {
    switch phase {
    case .idle, .quietCheck:
      nil
    case .checking:
      CornerCardState(line: UpdateWords.checking, cancel: UpdateWords.cancel, mark: .going)
    case .current:
      CornerCardState(line: UpdateWords.current, mark: .done)
    case .available(let release):
      CornerCardState(
        line: UpdateWords.available(release.version),
        detail: UpdateWords.reopensAfter,
        action: UpdateWords.update,
        cancel: UpdateWords.dismiss,
        mark: .offered
      )
    case .downloading(_, let received):
      CornerCardState(
        line: UpdateWords.downloading,
        progress: received,
        percent: ViewerWords.percent(Int(received * Double(ViewerPresenter.percentScale))),
        widestPercent: ViewerWords.percent(ViewerPresenter.percentScale),
        cancel: UpdateWords.cancel,
        mark: .going
      )
    case .verifying(let release):
      CornerCardState(line: UpdateWords.verifying(release.version), cancel: UpdateWords.cancel, mark: .going)
    case .preparing:
      CornerCardState(line: UpdateWords.preparing, cancel: UpdateWords.cancel, mark: .going)
    case .waiting:
      CornerCardState(
        line: UpdateWords.ready,
        detail: UpdateWords.reopensWhenEnded,
        cancel: UpdateWords.cancel,
        mark: .offered
      )
    case .reopening:
      CornerCardState(line: UpdateWords.reopening, mark: .going)
    case .failed(let failure, _):
      // What went wrong and what to do is shown whole.
      CornerCardState(
        line: UpdateWords.message(failure),
        lineLimit: nil,
        detail: UpdateWords.detail(failure),
        action: failure.canRetry ? UpdateWords.retry : nil,
        cancel: failure.canDismiss ? UpdateWords.dismiss : nil,
        mark: .problem
      )
    }
  }
}
