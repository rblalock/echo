/// A row of the panel the keyboard and the pointer can light: a Mac, by its id, or Settings… or Quit. Its own type,
/// so no Mac's address can be taken for Settings or Quit.
public enum PanelRow: Hashable, Sendable {
  /// A Mac, by its id.
  case mac(String)
  /// Settings….
  case settings
  /// Checks for a newer Echo.
  case checkUpdates
  /// Quit Echo.
  case quit
}
