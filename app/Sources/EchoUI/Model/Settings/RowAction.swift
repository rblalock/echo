/// A button at the end of a Setup or Settings row: the one step that moves it on.
public struct RowAction: Equatable, Sendable {
  /// "Get Tailscale", "Try Again", "Show in Finder".
  public var title: String
  /// What a click sends.
  public var event: SettingsEvent

  /// Creates the button.
  public init(title: String, event: SettingsEvent) {
    self.title = title
    self.event = event
  }
}
