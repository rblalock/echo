import CoreGraphics
import EchoUI

/// What Settings keeps of its own: the section shown, the sidebar, where the window buttons end, and this Mac's name
/// and icon while they are changed here.
struct SettingsSession: Equatable {
  /// The section shown.
  var section = SettingsSection.sharing
  /// Beside the card or hidden.
  var sidebar = SidebarMode.shown
  /// Where the window buttons end, measured by the window.
  var windowButtons = MainLayout.windowButtons
  /// This Mac's name and icon while the person changes them here.
  var editing: MacEdit?
}
