#if DEBUG
  extension PreviewStates {
    static let updateChecking = CornerCardState(line: "Checking for updates…", cancel: "Cancel", mark: .going)
    static let updateCurrent = CornerCardState(line: "Echo is up to date.", mark: .done)
    static let updateAvailable = CornerCardState(
      line: "Echo 1.2.0",
      detail: "Reopens after updating.",
      action: "Update",
      cancel: "Dismiss",
      mark: .offered
    )
    static let updateDownloading = CornerCardState(
      line: "Downloading update…",
      progress: 0.42,
      percent: "42%",
      widestPercent: "100%",
      cancel: "Cancel",
      mark: .going
    )
    static let updateVerifying = CornerCardState(line: "Verifying Echo 1.2.0…", cancel: "Cancel", mark: .going)
    static let updatePreparing = CornerCardState(line: "Preparing update…", cancel: "Cancel", mark: .going)
    static let updateReopening = CornerCardState(line: "Updating and reopening…", mark: .going)
    static let updateWaiting = CornerCardState(
      line: "Update ready",
      detail: "Echo will reopen when your session ends.",
      cancel: "Cancel",
      mark: .offered
    )
    static let updateFailed = CornerCardState(
      line: "Echo is open in another account.",
      lineLimit: nil,
      detail: "Quit Echo in every account, then try again.",
      action: "Retry",
      cancel: "Dismiss",
      mark: .problem
    )
  }
#endif
