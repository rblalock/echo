/// About: the app's icon, name and version, a note, and whether Echo checks for updates by itself.
public struct AboutPageState: Equatable, Sendable {
  /// "Echo".
  public var name: String
  /// "Version 1.0 (77)".
  public var version: String
  /// The closing note.
  public var note: String
  /// The switch for checking for updates by itself; nil in a build that can't update itself.
  public var checksForUpdates: SwitchRowState?

  /// Creates the page.
  public init(name: String, version: String, note: String, checksForUpdates: SwitchRowState?) {
    self.name = name
    self.version = version
    self.note = note
    self.checksForUpdates = checksForUpdates
  }
}
