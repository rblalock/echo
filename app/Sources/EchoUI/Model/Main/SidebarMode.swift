/// How the sidebar stands beside the card.
public enum SidebarMode: Equatable, Sendable {
  /// Beside the card, taking its room.
  case shown
  /// Hidden: the card takes the whole window.
  case hidden
}
