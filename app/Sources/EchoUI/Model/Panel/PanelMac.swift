/// One of the person's other Macs in the panel.
public struct PanelMac: Equatable, Sendable, Identifiable {
  /// Whether it can be opened now.
  public enum Reach: Equatable, Sendable {
    /// Sharing: a click opens it.
    case open
    /// Listed but can't be opened: not sharing, or offline.
    case closed
    /// Being opened.
    case opening
  }

  /// Its identity in lists.
  public var id: String
  /// Its name.
  public var name: String
  /// "Sharing", "Not sharing", "Offline", "Connecting…".
  public var detail: String
  /// The symbol for its kind of Mac.
  public var symbol: String
  /// Whether a green dot goes before the detail.
  public var isSharing: Bool
  /// Whether it is drawn faded, as an offline Mac is.
  public var isDimmed: Bool
  /// Whether it can be opened now.
  public var reach: Reach
  /// "Open", shown on the row the pointer is on.
  public var open: String

  /// Whether it can be opened now: the pointer and the arrows light it, and a click opens it.
  public var canOpen: Bool {
    reach == .open
  }

  /// Whether it is being opened now.
  public var isOpening: Bool {
    reach == .opening
  }

  /// Creates the row.
  public init(
    id: String,
    name: String,
    detail: String,
    symbol: String,
    isSharing: Bool,
    isDimmed: Bool,
    reach: Reach,
    open: String
  ) {
    self.id = id
    self.name = name
    self.detail = detail
    self.symbol = symbol
    self.isSharing = isSharing
    self.isDimmed = isDimmed
    self.reach = reach
    self.open = open
  }
}
