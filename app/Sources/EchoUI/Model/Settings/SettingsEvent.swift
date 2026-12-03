/// What the person does in Setup or Settings.
public enum SettingsEvent: Equatable, Sendable {
  /// Turns Share this Mac on or off.
  case share(Bool)
  /// Whether a new Mac may control this one, as the prompt starts.
  case newMacsControl(Bool)
  /// Asks for a permission, by its row's id.
  case allow(String)
  /// Opens a permission's pane in System Settings, by its row's id.
  case openSettings(String)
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
  /// Whether system shortcuts, such as ⌘Space, go to the other Mac while controlling.
  case systemShortcuts(Bool)
}
