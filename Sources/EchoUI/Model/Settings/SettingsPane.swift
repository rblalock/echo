/// Settings' panes, in the sidebar's order.
public enum SettingsPane: String, CaseIterable, Sendable, Identifiable {
  /// Sharing this Mac, its permissions and Open at Login.
  case sharing
  /// The Macs allowed to open this one, and the others found.
  case macs
  /// How the other Mac's picture shows.
  case picture
  /// Shortcuts while controlling.
  case keyboard
  /// The app's name and version.
  case about

  /// Its identity in lists.
  public var id: String {
    rawValue
  }

  /// The pane's symbol.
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
