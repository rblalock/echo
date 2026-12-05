/// The note on the shared Mac when the other Mac clicks one of Echo's own windows, which Echo doesn't let it use.
public struct GuardNoteState: Equatable, Sendable {
  /// "Echo can't be used from another Mac".
  public var title: String
  /// "Use Echo's windows on Studio itself."
  public var detail: String

  /// Creates the state.
  public init(title: String, detail: String) {
    self.title = title
    self.detail = detail
  }
}
