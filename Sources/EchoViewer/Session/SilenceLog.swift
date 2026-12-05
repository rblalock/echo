/// The silences of one link worth a line in the log: a quarter of a second or more without a clock reply, with how
/// it ended and the frames that still came meanwhile. A day of visits read this way says which silences pass by
/// themselves and which don't, and so when a standby is worth dialling.
struct SilenceLog {
  /// How a silence ended.
  enum Outcome: String {
    /// The link answered again.
    case answered = "it answered again"
    /// A standby link took over.
    case handedOver = "a standby took over"
    /// The session gave the link up.
    case gaveUp = "the link was given up"
    /// The session ended for another reason, such as the person leaving.
    case ended = "the session ended"
  }

  // Replies come every 50 ms; a gap of a few of them is the usual Wi-Fi swing.
  static let noticed = Duration.milliseconds(250)

  // Frames arrived in the session by the last reply.
  private var arrivedByReply = 0
  // Whether the silence since the last reply has been said to go on, and whether it has been said to end.
  private var said = false
  private var closed = false

  /// A reply came.
  ///
  /// - Parameters:
  ///   - lastReply: When the reply before it came, on the session's clock.
  ///   - now: Now, on the same clock.
  ///   - arrived: Frames arrived in the session so far.
  /// - Returns: The line for the silence it ends, if that was one.
  mutating func replied(after lastReply: Duration, at now: Duration, arrived: Int) -> String? {
    defer {
      arrivedByReply = arrived
      said = false
      closed = false
    }
    return ended(since: lastReply, at: now, arrived: arrived, .answered)
  }

  /// The silence goes on: said once, as it passes a quarter of a second, so one that never ends is logged too.
  ///
  /// - Parameters:
  ///   - lastReply: When the last reply came.
  ///   - now: Now.
  /// - Returns: The line, the first time only.
  mutating func checked(lastReply: Duration, at now: Duration) -> String? {
    guard !said, !closed, now - lastReply >= Self.noticed else {
      return nil
    }
    said = true
    return "Silent for \(Self.ms(now - lastReply)) so far"
  }

  /// The line for the silence going on as it ends, if it is one; once only.
  ///
  /// - Parameters:
  ///   - lastReply: When the last reply came.
  ///   - now: Now.
  ///   - arrived: Frames arrived in the session so far.
  ///   - outcome: How it ended.
  /// - Returns: The line.
  mutating func ended(since lastReply: Duration, at now: Duration, arrived: Int, _ outcome: Outcome) -> String? {
    guard !closed, now - lastReply >= Self.noticed else {
      return nil
    }
    closed = true
    let meanwhile = arrived - arrivedByReply
    return "Silent for \(Self.ms(now - lastReply)), \(meanwhile) frames arrived meanwhile; \(outcome.rawValue)"
  }

  private static func ms(_ duration: Duration) -> String {
    "\(Int((duration / .milliseconds(1)).rounded())) ms"
  }
}
