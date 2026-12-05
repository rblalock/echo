import EchoLink

/// When a link that still works has been poisoned: QUIC's probe timeout, read from Network's report each second, has
/// stayed past ``poisonedAfter`` for ``lasting`` on a path whose least round trip is small. Such a link waits seconds
/// before it even probes after any loss, and only a new connection clears that. The session logs each time this says
/// so, beside the stalls that follow or don't, and acts on nothing yet: a standby dialled for a link that works costs
/// the shared Mac a session, so the trigger waits until the log shows how often it would fire and how many stalls it
/// would have spared.
struct RefreshRule {
  // Not yet measured on this side: the shared Mac's end of three stuck connections carried probe timeouts of 1.7–5.1 s
  // on a path whose round trip is 4–5 ms, and the log of this rule says how this Mac's end compares.
  static let poisonedAfter = Duration.milliseconds(1_500)
  // Three readings a second apart, so one swing isn't taken for the state.
  static let lasting = Duration.seconds(2)
  // A direct path between the two Macs measured 8–40 ms, a relayed one 73–84: only a direct path is judged, as a long
  // one's own probe timeout is long.
  static let shortPath = Duration.milliseconds(50)

  // Since when the link has looked poisoned, and whether that was said.
  private var since: Duration?
  private var said = false

  /// A reading of the link, nil when Network gave none.
  ///
  /// - Parameters:
  ///   - health: What QUIC believes of the path, or nil: no evidence, which starts the count again.
  ///   - now: When, on the session's clock.
  /// - Returns: Whether the link is poisoned now, said once each time it becomes so.
  mutating func read(_ health: LinkHealth?, at now: Duration) -> Bool {
    guard let health, health.least < Self.shortPath, health.probeTimeout > Self.poisonedAfter else {
      since = nil
      said = false
      return false
    }
    let from = since ?? now
    since = from
    guard !said, now - from >= Self.lasting else {
      return false
    }
    said = true
    return true
  }
}
