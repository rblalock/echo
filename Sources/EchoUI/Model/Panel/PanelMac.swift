/// One of the person's other Macs in the panel.
public struct PanelMac: Equatable, Sendable, Identifiable {
  /// Whether it can be opened now.
  public enum Reach: Equatable, Sendable {
    /// A click opens it, or shows it on the main window's card.
    case open
    /// Listed but can't be opened: not sharing, or offline.
    case closed
    /// Being opened.
    case opening
  }

  /// The dot before its detail.
  public enum Dot: Equatable, Sendable {
    /// Green: sharing.
    case live
    /// Orange: take care, as for a Mac that answered with another key.
    case caution
    /// Blue: open in a window here.
    case open
  }

  /// Its identity in lists.
  public var id: String
  /// Its name.
  public var name: String
  /// "Sharing", "Not sharing", "Offline", "Connecting…", "Open here".
  public var detail: String
  /// The symbol for its kind of Mac.
  public var symbol: String
  /// The dot before the detail, if any.
  public var dot: Dot?
  /// What the detail says while the pointer is on the row, such as what would open it; nil keeps the detail.
  public var hint: String?
  /// Whether it is drawn faded, as an offline Mac is.
  public var isDimmed: Bool
  /// Whether it can be opened now.
  public var reach: Reach
  /// "Open", "Switch", "Show" or "Check…", shown on the row the pointer is on.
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
    dot: Dot?,
    hint: String?,
    isDimmed: Bool,
    reach: Reach,
    open: String
  ) {
    self.id = id
    self.name = name
    self.detail = detail
    self.symbol = symbol
    self.dot = dot
    self.hint = hint
    self.isDimmed = isDimmed
    self.reach = reach
    self.open = open
  }

  /// What the detail says: its hint while the pointer is on the row, else its state.
  ///
  /// - Parameter hovering: Whether the pointer is on the row.
  /// - Returns: The detail to draw.
  public func detail(hovering: Bool) -> String {
    hovering ? hint ?? detail : detail
  }
}
