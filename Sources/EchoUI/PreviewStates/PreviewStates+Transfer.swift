#if DEBUG
  extension PreviewStates {
    static let sendingOne = TransferState(
      line: "Sending report.pdf to Studio…",
      progress: 0.4,
      percent: "40%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let sendingSeveral = TransferState(
      line: "Sending 12 items to Studio…",
      detail: "and 1 more after it",
      progress: 0.72,
      percent: "72%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let gettingPromised = TransferState(line: "Getting IMG_0412.heic…", mark: .going)
    static let droppedThere = TransferState(line: "report.pdf was dropped on Studio.", mark: .done)
    static let savedThere = TransferState(
      line: "project is in that folder on Studio.",
      detail: "3 links that point outside the folder weren't sent.",
      mark: .done
    )
    static let shownThere = TransferState(
      line: "Shown in Finder on Studio",
      detail: "report.pdf couldn't go there. Move it to keep it: it goes in a week.",
      mark: .problem
    )
    static let copiedThere = TransferState(line: "Copied to Studio. Press ⌘V there to paste.", mark: .done)
    static let pasteSendingLate = TransferState(
      line: "Sending Picture.png to Studio…",
      progress: 0.55,
      percent: "55%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let offeredToBring = TransferState(
      line: "Bring movie.mov here?",
      detail: "1.2 GB on Studio",
      action: "Bring",
      cancel: "Cancel",
      mark: .offered
    )
    static let gettingCopy = TransferState(
      line: "Getting report.pdf from Studio…",
      progress: 0.4,
      percent: "40%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let copiedFrom = TransferState(line: "Copied from Studio. Press ⌘V to paste.", mark: .done)
    static let transferFailed = TransferState(
      line: "The connection dropped. report.pdf wasn't sent.",
      mark: .problem
    )

    static var dropping: ViewerChromeState {
      var state = controlling
      state.dropping = true
      state.note = "Drop to send to Studio"
      state.statsLines = []
      return state
    }

    static var dropWhileWatching: ViewerChromeState {
      var state = controlling
      state.mode = .watching
      state.note = "Take control to drop files there."
      state.statsLines = []
      return state
    }
  }
#endif
