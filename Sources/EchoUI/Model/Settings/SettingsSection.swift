/// Settings' sections, in the sidebar's order.
public enum SettingsSection: String, CaseIterable, Sendable, Identifiable {
  /// Sharing this Mac, its name and icon, Open at Login and the permissions.
  case sharing
  /// The Macs allowed to open this one, those it opens, and the others found.
  case macs
  /// How the other Mac's picture shows.
  case picture
  /// The control shortcut, and the keys that go across while controlling.
  case keyboard
  /// The app's name and version.
  case about

  /// Its identity in lists.
  public var id: String {
    rawValue
  }

  /// The section's symbol, in its tile in the sidebar.
  public var symbol: String {
    switch self {
    case .sharing: "rectangle.on.rectangle"
    case .macs: "laptopcomputer"
    case .picture: "photo"
    case .keyboard: "keyboard"
    case .about: "info.circle"
    }
  }
}
