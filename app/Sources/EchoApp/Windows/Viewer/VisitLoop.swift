import EchoLink
import EchoViewer

/// A visit's connections, one after another: each runs until its link ends, then ``ReconnectRule`` says whether to
/// try again. Every step first asks whether the visit is still the current one, so a visit the person disconnected,
/// or replaced, never changes what the next one shows.
struct VisitLoop {
  /// One connection's end: why it ended, and how long it lasted once the Mac let this one in (nil when it never did);
  /// nil once the visit is over.
  typealias Attempt = () async -> (ended: LinkError, inFor: Duration?)?

  let rule: ReconnectRule
  /// Waits between tries; the clock's sleep outside tests.
  let pause: (Duration) async throws -> Void
  /// The time now, from any fixed point.
  let now: () -> Duration

  /// Connects until the rule ends the visit.
  ///
  /// - Parameters:
  ///   - isCurrent: Whether the visit is still the one shown.
  ///   - attempt: One connection.
  ///   - watched: What the visit showed when the link ended, if the Mac had let this one in.
  ///   - retrying: Called before each wait, with what the visit showed, while it is current.
  /// - Returns: How the visit ended, or nil when it stopped being current or was cancelled.
  func run(
    isCurrent: () -> Bool,
    attempt: Attempt,
    watched: () -> Watching?,
    retrying: (Watching) -> Void
  ) async -> ViewerEnding? {
    var droppedAt: Duration?
    var tries = 0
    while isCurrent(), !Task.isCancelled {
      guard let (ended, inFor) = await attempt(), isCurrent() else {
        return nil
      }
      let at = now()
      let wasIn = watched()
      // A connection that got in but dropped at once, as one the other Mac keeps ending, starts no new two minutes, so
      // such a visit can't redial at handshake speed for ever.
      let stayed = (inFor ?? .zero) >= rule.every
      if stayed || wasIn != nil && droppedAt == nil {
        droppedAt = at
        tries = 0
      }
      let since = droppedAt.map { at - $0 } ?? .zero
      let step = rule.next(after: ended, wasIn: wasIn != nil, stopped: wasIn?.ended == true, since: since, tries: tries)
      tries += 1
      switch step {
      case .end(let ending):
        return ending
      case .retry(let after):
        // The rule tries again only after the Mac let this one in, so there is always a picture to pause.
        if let wasIn {
          retrying(wasIn)
        }
        guard (try? await pause(after)) != nil, isCurrent() else {
          return nil
        }
      }
    }
    return nil
  }
}
