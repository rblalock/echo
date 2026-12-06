import SwiftUI

/// What Settings draws: the sidebar, the title band's words, and every section's page, of which the chosen one shows.
public struct SettingsState: Equatable, Sendable {
  /// The sidebar, with the section chosen.
  public var sidebar: SettingsSidebarState
  /// "Settings", first in the title band.
  public var title: String
  /// The chosen section's name, after it.
  public var sectionTitle: String
  /// Every section's page, in the sidebar's order. All are kept, so turning to another section only shows its page.
  public var pages: [SettingsPage]
  /// Where the window buttons end, which the toggle and the title band's words keep clear of
  /// (``MainLayout/windowButtons``).
  public var windowButtons: CGPoint

  /// Creates the state.
  public init(
    sidebar: SettingsSidebarState,
    title: String,
    sectionTitle: String,
    pages: [SettingsPage],
    windowButtons: CGPoint
  ) {
    self.sidebar = sidebar
    self.title = title
    self.sectionTitle = sectionTitle
    self.pages = pages
    self.windowButtons = windowButtons
  }
}
