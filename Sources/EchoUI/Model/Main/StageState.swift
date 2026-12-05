/// What the card's stage shows under its header.
public enum StageState: Equatable, Sendable {
  /// The page of the Mac chosen in the sidebar.
  case mac(MacPageState)
  /// The page for no Macs yet, or for "Add a Mac…".
  case empty(EmptyPageState)
  /// Connecting, with its words and Cancel.
  case connecting(ViewerMessage)
  /// A visit without a picture: a code to check, a wait, or how it ended.
  case message(ViewerMessage)
  /// The other Mac's picture.
  case picture
}
