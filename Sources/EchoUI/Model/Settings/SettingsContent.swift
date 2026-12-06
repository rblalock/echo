/// The rows of a section's page.
public enum SettingsContent: Equatable, Sendable {
  /// This Mac, sharing it, and the permissions it needs.
  case sharing(SharingPageState)
  /// The Macs that open this one and those it opens.
  case macs(MacsPageState)
  /// How the other Mac's picture shows.
  case picture(PicturePageState)
  /// The control shortcut and the keys that go across.
  case keyboard(KeyboardPageState)
  /// The app's name and version.
  case about(AboutPageState)
}
