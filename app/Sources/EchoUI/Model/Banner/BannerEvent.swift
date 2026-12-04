/// What the person at the shared Mac does with the banner.
public enum BannerEvent: Equatable, Sendable {
  /// Ends the session.
  case stop
  /// Takes the step that gives the Mac connected what this one can't yet, as the permission's row would.
  case fix(SettingsEvent)
}
