import EchoLink

/// What a visit does when its link ends: a drop after the Mac let this one in is tried again at once, then every two
/// seconds for two minutes; anything else ends the visit. A link given up after a silence waits for its first try
/// too, as a standby was dialled each second already. An end that follows Screen Recording off there is Echo reopening
/// there, as turning it on makes it do: it is tried again too, never at once, as the copy there is still quitting.
public struct ReconnectRule: Sendable {
  /// What to do next.
  public enum Step: Equatable, Sendable {
    /// Wait this long, then connect again.
    case retry(after: Duration)
    /// End the visit.
    case end(ViewerEnding)
  }

  /// The time between tries.
  public static let every = Duration.seconds(2)
  /// How long a visit tries after a drop.
  public static let lasting = Duration.seconds(120)

  var every = ReconnectRule.every
  var lasting = ReconnectRule.lasting

  /// The rule as Echo uses it.
  public init() {}

  /// The next step after a link ended.
  ///
  /// - Parameters:
  ///   - error: Why it ended.
  ///   - wasIn: Whether the Mac had let this one in.
  ///   - stopped: Whether the person there ended the session.
  ///   - reopening: Whether Echo is reopening on the other Mac after Screen Recording was turned on there, so an end,
  ///     even its goodbye, is the copy there quitting.
  ///   - since: How long ago the link first dropped, while trying again.
  ///   - tries: The tries since it dropped: the first goes at once, as most drops are a link that died while the path
  ///     is fine.
  ///   - givenUp: Whether the link was given up after a silence, standbys tried meanwhile.
  /// - Returns: Whether to connect again, and when.
  func next(
    after error: LinkError,
    wasIn: Bool,
    stopped: Bool,
    reopening: Bool,
    since: Duration,
    tries: Int,
    givenUp: Bool
  ) -> Step {
    if stopped, !reopening {
      return .end(.stopped)
    }
    let ending = ViewerEnding(error)
    // A real answer from the Mac, such as a no or another key, ends the visit even while it reopens.
    guard wasIn, case .cantReach = ending else {
      return .end(ending)
    }
    guard since < lasting else {
      return .end(.cantReach(afterDrop: true))
    }
    return .retry(after: tries == 0 && !reopening && !givenUp ? .zero : every)
  }

  /// Whether an end is Echo reopening on the other Mac: the person there ended nothing, but turned on Screen
  /// Recording, which makes Echo quit and open again.
  ///
  /// - Parameter watching: What the visit showed when the link ended.
  /// - Returns: Whether it ended while the Mac couldn't share its screen.
  public static func reopens(_ watching: Watching?) -> Bool {
    watching?.ended == true && watching?.pictureProblem == .screenRecordingOff
  }
}
