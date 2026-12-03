/// Whether the shared Mac lets this viewer control it.
public enum ControlLeave: Equatable, Sendable {
  /// It may.
  case allowed
  /// The person there let it watch only.
  case watchOnly
  /// Not until Accessibility is on for Echo there.
  case needsAccessibility
}
