/// The Mac watching or controlling this one, first in the panel, with Stop.
public struct PanelPerson: Equatable, Sendable {
  /// Its name.
  public var name: String
  /// The SF Symbol for the kind of Mac.
  public var symbol: String
  /// "Controlling · since 10:31".
  public var detail: String
  /// "Stop".
  public var stop: String
  /// What this Mac can't give it, as the banner says: "Echo needs Screen Recording to share it."; nil for none.
  public var fix: String?

  /// Creates the row.
  public init(name: String, symbol: String, detail: String, stop: String, fix: String? = nil) {
    self.name = name
    self.symbol = symbol
    self.detail = detail
    self.stop = stop
    self.fix = fix
  }
}
