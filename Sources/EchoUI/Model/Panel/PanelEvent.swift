/// What the person does in the panel.
public enum PanelEvent: Equatable, Sendable {
  /// Turns sharing on or off.
  case share(Bool)
  /// Ends the session of the Mac using this one.
  case stop
  /// Opens a Mac on the main window's card, brings the window forward, or switches to it from the Mac open now.
  case open(id: String)
  /// Opens Settings.
  case settings
  /// Opens Settings at the Macs.
  case showMacs
  /// Opens Setup.
  case openSetup
  /// Puts away that the Macs paired before must pair again.
  case pairAgainSeen
  /// Checks for a newer Echo.
  case checkUpdates
  /// Quits Echo.
  case quit
  /// Closes the panel.
  case close
}
