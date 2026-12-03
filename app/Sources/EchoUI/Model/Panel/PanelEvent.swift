/// What the person does in the panel.
public enum PanelEvent: Equatable, Sendable {
  /// Turns sharing on or off.
  case share(Bool)
  /// Ends the session of the Mac using this one.
  case stop
  /// Opens a Mac in a viewer window.
  case open(id: String)
  /// Opens Settings.
  case settings
  /// Quits Echo.
  case quit
  /// Closes the panel.
  case close
}
