/// This Mac at the top of Settings' sidebar: its icon, its name, and whether it is shared.
public struct ThisMacSummary: Equatable, Sendable {
  /// Its name, as the person chose it or its own.
  public var name: String
  /// The SF Symbol for its icon.
  public var symbol: String
  /// "Sharing" or "Not shared".
  public var status: String
  /// Whether it is shared, which lights its dot.
  public var isSharing: Bool

  /// Creates the summary.
  public init(name: String, symbol: String, status: String, isSharing: Bool) {
    self.name = name
    self.symbol = symbol
    self.status = status
    self.isSharing = isSharing
  }
}
