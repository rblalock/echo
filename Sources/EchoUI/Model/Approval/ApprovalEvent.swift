/// What the person at the shared Mac does with the prompt.
public enum ApprovalEvent: Equatable, Sendable {
  /// Turns "Let it control this Mac" on or off.
  case letControl(Bool)
  /// Turns "Remember this Mac" on or off.
  case remember(Bool)
  /// Allows the Mac asking.
  case allow
  /// Doesn't allow it.
  case deny
}
