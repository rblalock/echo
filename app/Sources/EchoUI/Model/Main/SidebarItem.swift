/// A row of the sidebar that can be chosen: one of the other Macs, by its id, or "Add a Mac…".
public enum SidebarItem: Hashable, Sendable {
  /// One of the other Macs.
  case mac(String)
  /// "Add a Mac…".
  case add
}
