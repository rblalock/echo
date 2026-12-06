/// Settings' sidebar: This Mac, the sections, and the version at its foot.
public struct SettingsSidebarState: Equatable, Sendable {
  /// Beside the card or hidden.
  public var mode: SidebarMode
  /// The toggle's words.
  public var toggle: SidebarToggleState
  /// This Mac, at the top.
  public var thisMac: ThisMacSummary
  /// The sections, in order.
  public var sections: [SettingsSectionRow]
  /// The section chosen.
  public var selected: SettingsSection
  /// What VoiceOver calls the list of sections.
  public var label: String
  /// "Echo 1.0", quietly at the foot.
  public var version: String

  /// Creates the sidebar.
  public init(
    mode: SidebarMode,
    toggle: SidebarToggleState,
    thisMac: ThisMacSummary,
    sections: [SettingsSectionRow],
    selected: SettingsSection,
    label: String,
    version: String
  ) {
    self.mode = mode
    self.toggle = toggle
    self.thisMac = thisMac
    self.sections = sections
    self.selected = selected
    self.label = label
    self.version = version
  }
}
