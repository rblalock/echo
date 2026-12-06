/// Macs: the Macs allowed to open this one, the ones this Mac opens, and the others found.
public struct MacsPageState: Equatable, Sendable {
  /// The Macs allowed to open this one without asking.
  public var allowed: MacListState
  /// The Macs this one opens as paired.
  public var opened: MacListState
  /// The Macs found that neither open this one nor are opened from it.
  public var others: MacListState
  /// "Forget", on a row and in the question it asks first.
  public var forget: String

  /// Creates the page.
  public init(allowed: MacListState, opened: MacListState, others: MacListState, forget: String) {
    self.allowed = allowed
    self.opened = opened
    self.others = others
    self.forget = forget
  }
}
