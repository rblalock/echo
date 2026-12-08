/// What the person does in Setup or Settings.
public enum SettingsEvent: Equatable, Sendable {
  /// Turns Settings to a section.
  case choose(SettingsSection)
  /// Hides or shows Settings' sidebar.
  case toggleSidebar
  /// Turns Share this Mac on or off.
  case share(Bool)
  /// Whether a new Mac may control this one, as the prompt starts.
  case newMacsControl(Bool)
  /// Opens the guide to allow a permission, by its row's id.
  case allow(String)
  /// Reopens Echo, so it sees a permission turned on.
  case reopen
  /// Turns Open at Login on or off.
  case openAtLogin(Bool)
  /// A remembered Mac may no longer open this one without asking, by its row's id.
  case forget(String)
  /// This Mac no longer opens a Mac as paired, by its row's id.
  case forgetOpened(String)
  /// Whether the stats show over the picture at first.
  case showStats(Bool)
  /// Turns checking for updates by itself on or off.
  case checksForUpdates(Bool)
  /// Whether system shortcuts, such as ⌘Space, go to the other Mac while controlling.
  case systemShortcuts(Bool)
  /// Starts recording the control shortcut, or stops.
  case recordShortcut
  /// Gives the control shortcut back to ⌘Esc.
  case resetShortcut
  /// Opens Tailscale's download page.
  case getTailscale
  /// Opens the Tailscale app, where the person signs in.
  case openTailscale
  /// Shows Echo in Finder, so it can be moved to Applications.
  case showInFinder
  /// Opens Login Items in System Settings, where Open at login waits for approval.
  case openLoginItems
  /// Opens the editor of this Mac's name and icon.
  case editThisMac
  /// Something the person does in that editor.
  case editor(MacEditorEvent)
}
