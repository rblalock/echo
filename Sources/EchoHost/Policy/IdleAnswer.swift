/// Whether sharing closed for an update, and if not, when it may.
public enum IdleAnswer: Equatable, Sendable {
  /// Closed: no Mac is let in from now on.
  case closed
  /// Not idle yet: ask again after this long.
  case retry(after: Duration)
}
