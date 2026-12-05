/// A button under a viewer message, such as "Ask again", and what it does.
public struct ViewerAction: Equatable, Sendable {
  /// Its title.
  public var title: String
  /// What it does.
  public var event: ViewerEvent
  /// Whether it is the answer the message asks for: drawn in the accent colour, and pressed by Return.
  public var isDefault: Bool

  /// Creates the button.
  public init(title: String, event: ViewerEvent, isDefault: Bool = false) {
    self.title = title
    self.event = event
    self.isDefault = isDefault
  }
}
