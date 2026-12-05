import AppKit

/// Echo's Dock icon, decided in this one place: Echo lives in the menu bar, and is in the Dock and the app switcher
/// only while its main window is open, minimised included. Settings or Setup open alone leave it out.
enum DockPresence {
  /// Puts Echo in the Dock or takes it out.
  ///
  /// - Parameter windowOpen: Whether the main window is open, minimised included.
  static func settle(windowOpen: Bool) {
    NSApplication.shared.setActivationPolicy(windowOpen ? .regular : .accessory)
  }
}
