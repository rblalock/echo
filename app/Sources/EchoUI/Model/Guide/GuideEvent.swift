/// What the person does on the permission guide.
public enum GuideEvent: Equatable, Sendable {
  /// Closes the guide; the rows go on saying what's left.
  case close
  /// Reopens Echo, for when the person chose Later in macOS's Quit & Reopen.
  case reopen
  /// Shows Echo in Finder, so it can be moved to Applications.
  case showInFinder
}
