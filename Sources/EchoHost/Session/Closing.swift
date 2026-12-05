/// How this Mac ends the session running, as Stop, Forget, sharing off or a newer session ends it from here. The
/// viewer is told goodbye either way.
enum Closing: Equatable, Sendable {
  /// The picture stops.
  case goodbye
  /// The same viewer is back on a new link: the picture is kept running for the session that replaces this one.
  case handOver
}
