/// About: the app's icon, name and version, and a note.
public struct AboutPageState: Equatable, Sendable {
  /// "Echo".
  public var name: String
  /// "Version 1.0 (77)".
  public var version: String
  /// The closing note.
  public var note: String

  /// Creates the page.
  public init(name: String, version: String, note: String) {
    self.name = name
    self.version = version
    self.note = note
  }
}
