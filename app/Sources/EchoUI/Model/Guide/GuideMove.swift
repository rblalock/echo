/// What the guide asks first when Echo runs from where macOS moves downloaded apps: a drag would list a copy macOS
/// throws away.
public struct GuideMove: Equatable, Sendable {
  /// "Move Echo to Applications first, then open it from there."
  public var text: String
  /// "Show in Finder".
  public var action: String

  /// Creates the request.
  public init(text: String, action: String) {
    self.text = text
    self.action = action
  }
}
