/// A Mac in Settings' lists: one that may open this one, one this Mac opens, or another found.
public struct RememberedMac: Equatable, Sendable, Identifiable {
  /// Its identity in lists.
  public var id: String
  /// Its name.
  public var name: String
  /// "Can control" or "Can watch".
  public var detail: String
  /// Its symbol.
  public var symbol: String
  /// What Forget asks first: "Forget isswork?".
  public var forgetQuestion: String
  /// Under Forget's question: what forgetting it does.
  public var forgetDetail: String
  /// What Forget sends, or nil for a Mac that can't be forgotten.
  public var forgetEvent: SettingsEvent?

  /// Creates the row.
  public init(
    id: String,
    name: String,
    detail: String,
    symbol: String,
    forgetQuestion: String = "",
    forgetDetail: String = "",
    forgetEvent: SettingsEvent? = nil
  ) {
    self.id = id
    self.name = name
    self.detail = detail
    self.symbol = symbol
    self.forgetQuestion = forgetQuestion
    self.forgetDetail = forgetDetail
    self.forgetEvent = forgetEvent
  }
}
