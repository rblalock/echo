#if DEBUG
  extension PreviewStates {
    static let sendingOne = CornerCardState(
      line: "Sending report.pdf to Studio…",
      progress: 0.4,
      percent: "40%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let sendingSeveral = CornerCardState(
      line: "Sending 12 items to Studio…",
      detail: "and 1 more after it",
      progress: 0.72,
      percent: "72%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let gettingPromised = CornerCardState(line: "Getting IMG_0412.heic…", mark: .going)
    static let droppedThere = CornerCardState(line: "report.pdf was dropped on Studio.", mark: .done)
    static let savedThere = CornerCardState(
      line: "project is in that folder on Studio.",
      detail: "3 links that point outside the folder weren't sent.",
      mark: .done
    )
    static let shownThere = CornerCardState(
      line: "Shown in Finder on Studio",
      detail: "report.pdf couldn't go there. Move it to keep it: it goes in a week.",
      mark: .problem
    )
    static let copiedThere = CornerCardState(line: "Copied to Studio. Press ⌘V there to paste.", mark: .done)
    static let pasteSendingLate = CornerCardState(
      line: "Sending Picture.png to Studio…",
      progress: 0.55,
      percent: "55%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let offeredToBring = CornerCardState(
      line: "Bring movie.mov here?",
      detail: "1.2 GB on Studio",
      action: "Bring",
      cancel: "Cancel",
      mark: .offered
    )
    static let gettingCopy = CornerCardState(
      line: "Getting report.pdf from Studio…",
      progress: 0.4,
      percent: "40%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let copiedFrom = CornerCardState(line: "Copied from Studio. Press ⌘V to paste.", mark: .done)
    static let transferFailed = CornerCardState(
      line: "The connection dropped. report.pdf wasn't sent.",
      lineLimit: nil,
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
