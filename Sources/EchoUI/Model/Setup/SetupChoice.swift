/// How the person leaves Setup.
public enum SetupChoice: Equatable, Sendable {
  /// Closes it for now; it opens again next launch.
  case later
  /// Closes it for good.
  case done
}
