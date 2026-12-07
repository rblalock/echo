/// The person's choices at one moment, as presenters read them.
struct PreferenceValues: Equatable {
  var newMacsControl: Bool
  var showStats: Bool
  var systemShortcuts: Bool
  var checksForUpdates: Bool
  var controlShortcut: ControlShortcut
  var asked: Set<Permission>
}
