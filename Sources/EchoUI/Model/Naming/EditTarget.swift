/// The Mac whose name and icon are being changed: this Mac, or one of the others by its row's id.
public enum EditTarget: Hashable, Sendable {
  /// This Mac.
  case thisMac
  /// One of the other Macs, by its row's id.
  case mac(String)
}
