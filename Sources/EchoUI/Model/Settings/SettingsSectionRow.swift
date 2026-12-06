/// A section as the sidebar lists it.
public struct SettingsSectionRow: Equatable, Sendable, Identifiable {
  /// The section.
  public var section: SettingsSection
  /// Its name: "Sharing".
  public var title: String

  /// Its identity in lists.
  public var id: SettingsSection {
    section
  }

  /// Creates the row.
  public init(section: SettingsSection, title: String) {
    self.section = section
    self.title = title
  }
}
