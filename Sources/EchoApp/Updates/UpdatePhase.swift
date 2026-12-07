/// Where a check, download or install stands.
enum UpdatePhase: Equatable {
  /// Nothing under way, and nothing to say.
  case idle
  /// A check the person didn't ask for: it shows only if it finds a newer version.
  case quietCheck
  /// A check the person asked for.
  case checking
  /// This version is the newest, said for a moment.
  case current
  /// A newer version, offered.
  case available(UpdateRelease)
  /// Its image coming, with the share received, from 0 to 1.
  case downloading(UpdateRelease, Double)
  /// Its image's size and hash being checked against the feed.
  case verifying(UpdateRelease)
  /// The app in the image being checked and staged beside the installed one.
  case preparing
  /// Staged, and waiting for no session to be open.
  case waiting
  /// Swapped in, and the new version opening.
  case reopening
  /// What went wrong, and the release it was for, if any, which Retry downloads again.
  case failed(UpdateFailure, UpdateRelease?)

  /// Whether the card must be seen even while the main window is closed, as an install may end long after Update was
  /// clicked: a failure the person must deal with before Echo opens to sessions again.
  var mustShow: Bool {
    guard case .failed(let failure, _) = self else { return false }
    return !failure.canDismiss
  }
}
