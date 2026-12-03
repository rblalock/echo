/// A way of finding Macs, in Setup: what it found, and whether it works.
public struct FinderRowState: Equatable, Sendable {
  /// Its symbol.
  public var symbol: String
  /// Its title.
  public var title: String
  /// What it is for, or where it stands.
  public var detail: String
  /// "On" when it works; nil shows nothing.
  public var on: String?

  /// Creates the row.
  public init(symbol: String, title: String, detail: String, on: String?) {
    self.symbol = symbol
    self.title = title
    self.detail = detail
    self.on = on
  }
}
