/// What a session does while its link is silent, counted from the last clock reply. A connection that met a few
/// seconds of loss on a busy radio carries a round trip estimate of hundreds of milliseconds and a probe timeout of
/// seconds, doubling with each probe unanswered, and nothing resets that but a new connection: of nine such stalls, a
/// fresh dial on the same path connected at once in all nine (25–850 ms). So from ``standbyAfter`` a standby link is
/// dialled to the same Mac, one at a time and at most one a second, and one that connects while the link is still
/// silent takes over; one that connects after the link answered again is let go. Past ``givenUpAfter`` the link is
/// given up and the visit connects again as after any drop.
struct StallRule {
  /// What to do at a check.
  enum Step: Equatable {
    /// Nothing.
    case wait
    /// Dial a standby.
    case dialStandby
    /// Give the link up.
    case giveUp
  }

  // Not measured yet: fifteen missed replies, as they come every 50 ms, proposed so a standby is under way before the
  // second after which input is paused; to be set above the 99th percentile of the silences the log shows passing by
  // themselves, so a standby is rarely dialled for nothing.
  static let standbyAfter = Duration.milliseconds(750)
  // How long a standby is given, and the least time between two: a fresh dial on the same path connected in 25–850 ms,
  // so one that takes longer meets the same loss, and the next tries afresh.
  static let standbyLimit = Duration.seconds(1)
  // A second without a reply: input sent into the stall would be too late to post there, so the picture pauses and
  // nothing typed is sent.
  static let pausedAfter = Duration.seconds(1)
  // By now three or four standbys have failed, one a second at most, one at a time and each given a second: the path
  // itself is down. The link is given up, rather than waiting out QUIC's own 30 seconds, and the visit tries every two
  // seconds.
  static let givenUpAfter = Duration.seconds(5)

  private var dialling = false
  private var lastDial: Duration?

  /// The step at a check.
  ///
  /// - Parameters:
  ///   - silentFor: The time since the last reply.
  ///   - now: Now, on the session's clock.
  /// - Returns: What to do.
  mutating func check(silentFor: Duration, at now: Duration) -> Step {
    if silentFor > Self.givenUpAfter {
      return .giveUp
    }
    let rested = lastDial.map { now - $0 >= Self.standbyLimit } ?? true
    guard silentFor >= Self.standbyAfter, !dialling, rested else {
      return .wait
    }
    dialling = true
    lastDial = now
    return .dialStandby
  }

  /// A standby connected.
  ///
  /// - Parameter silentFor: The time since the last reply, now.
  /// - Returns: Whether it takes over: only while the link is still silent.
  mutating func connected(silentFor: Duration) -> Bool {
    dialling = false
    return silentFor >= Self.standbyAfter
  }

  /// A standby didn't connect; the next may be dialled once a second has passed since it was.
  mutating func failed() {
    dialling = false
  }

  /// Whether a silence pauses the picture.
  ///
  /// - Parameter silentFor: The time since the last reply.
  /// - Returns: Whether it does.
  static func pauses(silentFor: Duration) -> Bool {
    silentFor > pausedAfter
  }
}
