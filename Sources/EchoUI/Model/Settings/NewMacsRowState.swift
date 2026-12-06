/// The row choosing what a new Mac may do, as the prompt first offers it: watch and control, or only watch.
public struct NewMacsRowState: Equatable, Sendable {
  /// "New Macs can".
  public var title: String
  /// That each new Mac still asks.
  public var detail: String
  /// Its symbol.
  public var symbol: String
  /// "Watch and control".
  public var watchAndControl: String
  /// "Only watch".
  public var onlyWatch: String
  /// Whether a new Mac may control, as the prompt starts.
  public var control: Bool

  /// Creates the row.
  public init(title: String, detail: String, symbol: String, watchAndControl: String, onlyWatch: String, control: Bool)
  {
    self.title = title
    self.detail = detail
    self.symbol = symbol
    self.watchAndControl = watchAndControl
    self.onlyWatch = onlyWatch
    self.control = control
  }
}
