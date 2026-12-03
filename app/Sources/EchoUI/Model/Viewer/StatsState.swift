/// What the stats overlay over the picture shows.
public struct StatsState: Equatable, Sendable {
  /// The lines, in order.
  public var lines: [StatsLine]

  /// Creates the state.
  ///
  /// - Parameter lines: The lines.
  public init(lines: [StatsLine]) {
    self.lines = lines
  }
}
