/// A section's page on the card: its title, the line saying what it is for, and its rows.
public struct SettingsPage: Equatable, Sendable {
  /// The section it is.
  public var section: SettingsSection
  /// "Sharing", large at the top, and after "Settings" in the title band.
  public var title: String
  /// What the section is for, in one line; nil for none.
  public var lead: String?
  /// Its rows.
  public var content: SettingsContent

  /// Creates the page.
  public init(section: SettingsSection, title: String, lead: String?, content: SettingsContent) {
    self.section = section
    self.title = title
    self.lead = lead
    self.content = content
  }
}
