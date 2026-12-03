/// The person's choices at one moment, as presenters read them.
struct PreferenceValues: Equatable {
  var newMacsControl: Bool
  var showStats: Bool
  var systemShortcuts: Bool
  var asked: Set<Permission>
}
