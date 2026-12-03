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

  /// Creates the row.
  public init(name: String, symbol: String, detail: String, stop: String) {
    self.name = name
    self.symbol = symbol
    self.detail = detail
    self.stop = stop
  }
}
