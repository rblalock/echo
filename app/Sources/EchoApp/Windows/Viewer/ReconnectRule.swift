import EchoLink

/// What a visit does when its link ends: a drop after the Mac let this one in is tried again at once, then every two
/// seconds for two minutes; anything else ends the visit.
struct ReconnectRule {
  /// What to do next.
  enum Step: Equatable {
    /// Wait this long, then connect again.
    case retry(after: Duration)
    /// End the visit.
    case end(ViewerEnding)
  }

  static let every = Duration.seconds(2)
  static let lasting = Duration.seconds(120)

  var every = ReconnectRule.every
  var lasting = ReconnectRule.lasting

  /// The next step after a link ended.
  ///
  /// - Parameters:
  ///   - error: Why it ended.
  ///   - wasIn: Whether the Mac had let this one in.
  ///   - stopped: Whether the person there ended the session.
  ///   - since: How long ago the link first dropped, while trying again.
  ///   - tries: The tries since it dropped: the first goes at once, as most drops are a link that died while the path
  ///     is fine.
  /// - Returns: Whether to connect again, and when.
  func next(after error: LinkError, wasIn: Bool, stopped: Bool, since: Duration, tries: Int) -> Step {
    if stopped {
      return .end(.stopped)
    }
    let ending = ViewerEnding(error)
    guard wasIn, ending == .cantReach else {
      return .end(ending)
    }
    guard since < lasting else {
      return .end(.cantReach)
    }
    return .retry(after: tries == 0 ? .zero : every)
  }
}
