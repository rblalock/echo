/// What the person does in the main window.
public enum MainEvent: Equatable, Sendable {
  /// Chooses a row of the sidebar, whose page the card then shows.
  case select(SidebarItem)
  /// What the menu bar panel also does, from the sidebar: sharing on or off, Stop, a callout's button, Settings or
  /// Setup.
  case panel(PanelEvent)
  /// Opens Sharing in Settings, from this Mac's line saying what it needs.
  case fixSharing
  /// Enters or leaves full screen, from the header's button.
  case toggleFullScreen
  /// Hides or shows the sidebar, or shows it over the card.
  case toggleSidebar
  /// Puts away the sidebar shown over the card.
  case dismissSidebarOverlay
  /// Opens the Mac whose page shows, by its id.
  case open(id: String)
  /// Looks for the other Macs again.
  case lookAgain
  /// Something the person does in a visit: the header's controls, Disconnect, Cancel, a message's buttons.
  case viewer(ViewerEvent)
  /// Stays with the Mac shown, as the switch prompt asks.
  case stay
  /// Leaves the Mac shown for the one chosen.
  case confirmSwitch
  /// Starts changing a Mac's name, in place, or its name and icon in the editor.
  case edit(EditTarget, EditPlace)
  /// Something the person does while changing a Mac's name and icon.
  case editor(MacEditorEvent)
}
