/// What the person does in the viewer window's chrome.
public enum ViewerEvent: Equatable, Sendable {
  /// Only watch: nothing typed or clicked is sent.
  case watch
  /// Control the other Mac.
  case control
  /// Takes control, or gives it back.
  case toggleControl
  /// Shows or hides the stats.
  case toggleStats
  /// Fit or 100%.
  case scale(ViewerScale)
  /// Enters or leaves full screen.
  case toggleFullScreen
  /// Shows the display at this place in the list.
  case showDisplay(Int)
  /// Disconnect, Cancel or Close.
  case leave
  /// Asks the other Mac again after it said no.
  case askAgain
  /// The code here matches the one the other Mac shows.
  case codesMatch
  /// Asks the other Mac for the picture again after it stopped.
  case retryPicture
}
