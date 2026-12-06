/// A row with a switch.
public struct SwitchRowState: Equatable, Sendable {
  /// Its title.
  public var title: String
  /// What it is for, or where it stands.
  public var detail: String?
  /// Whether it is on.
  public var isOn: Bool
  /// Its symbol, in its tile; nil where the row has none of its own.
  public var symbol: String?

  /// Creates the row.
  public init(title: String, detail: String?, isOn: Bool, symbol: String? = nil) {
    self.title = title
    self.detail = detail
    self.isOn = isOn
    self.symbol = symbol
  }
}
