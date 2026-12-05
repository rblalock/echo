/// A problem under the switch it belongs to, as its own row: what went wrong, and the step that fixes it, if any.
public struct WarningRowState: Equatable, Sendable {
  /// What went wrong, or what it needs.
  public var text: String
  /// The step that fixes it; nil when there is none here.
  public var action: RowAction?

  /// Creates the row.
  public init(text: String, action: RowAction?) {
    self.text = text
    self.action = action
  }
}
