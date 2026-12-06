/// What the person does while changing a Mac's name and icon.
public enum MacEditorEvent: Equatable, Sendable {
  /// Types in the name.
  case name(String)
  /// Picks an icon.
  case icon(MacIcon)
  /// Puts back the Mac's own name and the icon its name suggests.
  case reset
  /// Keeps what shows, as Return or Save does, or clicking away.
  case save
  /// Puts back what was there, as Esc or Cancel does.
  case cancel
}
