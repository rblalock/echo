/// What fills the window while there is no picture: what happened and what to do, in two short lines.
public struct ViewerMessage: Equatable, Sendable {
  /// The icon: a symbol, or nil for Echo's mark.
  public var symbol: String?
  /// Whether the mark breathes, while connecting.
  public var isBusy: Bool
  /// Its title.
  public var title: String
  /// What to do.
  public var body: String
  /// The code to compare, while waiting for approval.
  public var code: String?
  /// A button under the text, if any.
  public var action: ViewerAction?

  /// Creates the message.
  public init(
    symbol: String?,
    isBusy: Bool,
    title: String,
    body: String,
    code: String? = nil,
    action: ViewerAction? = nil
  ) {
    self.symbol = symbol
    self.isBusy = isBusy
    self.title = title
    self.body = body
    self.code = code
    self.action = action
  }
}
