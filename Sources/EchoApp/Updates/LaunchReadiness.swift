/// Where a new copy opened to take over stands, read again on each change to it: ready once it has finished
/// launching and, given an install, said it is ready, in either order; failed once it has ended.
nonisolated enum LaunchReadiness: Equatable {
  /// Not yet.
  case waiting
  /// It took over.
  case ready
  /// It ended without taking over.
  case failed

  /// How the copy stands.
  ///
  /// - Parameters:
  ///   - launched: Whether it finished launching.
  ///   - ended: Whether it ended.
  ///   - acknowledged: Whether it said it is ready, or nothing asks it to.
  /// - Returns: Where it stands.
  static func of(launched: Bool, ended: Bool, acknowledged: Bool) -> Self {
    if ended {
      .failed
    } else if launched && acknowledged {
      .ready
    } else {
      .waiting
    }
  }
}
