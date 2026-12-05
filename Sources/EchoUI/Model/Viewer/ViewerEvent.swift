/// What the person does in a visit: its header's controls, its messages, and on the picture.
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
  /// Shows the display at this place in the list.
  case showDisplay(Int)
  /// Disconnect, Cancel or Close.
  case leave
  /// Opens the same Mac again after the visit ended: Open Again, Try Again, Ask Again.
  case again
  /// Closes the window once the visit has ended.
  case close
  /// Forgets the Mac this one pairs with at that address and pairs again, comparing a code.
  case pairAgain
  /// Opens the page where Echo's update is downloaded.
  case download
  /// The code here isn't the one the other Mac shows.
  case codesDiffer
  /// The code here matches the one the other Mac shows.
  case codesMatch
  /// Asks the other Mac for the picture again after it stopped.
  case retryPicture
  /// Cancels the files going to the other Mac or coming from it, or puts away files waiting to be asked for.
  case cancelTransfer
  /// Asks for the files waiting, copied on the other Mac.
  case bringFiles
}
