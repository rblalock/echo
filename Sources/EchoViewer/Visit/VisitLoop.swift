import EchoLink

/// A visit's sessions, one after another: each runs until its link ends, then ``ReconnectRule`` says whether to try
/// again, or until it hands over to a standby link that connected while its own was silent, which the next session
/// runs on at once. Every step first asks whether the visit is still the current one, so a visit the person
/// disconnected, or replaced, never changes what the next one shows.
public struct VisitLoop {
  // The goodbyes taken as the copy quitting there: the first try waits two seconds, so a copy still there to say one is
  // slow to quit, and gone by the next.
  private static let quittingGoodbyes = 1
  // A session whose link answered this long was a working one: its end starts the two minutes afresh, where one that
  // ended or handed over sooner counts toward the two minutes of the drop before, so a link that keeps failing at once
  // can't be tried at handshake speed for ever.
  private static let settled = Duration.seconds(2)

  /// One session, on the standby link the last one handed over or, when nil, on a link of its own; nil once the visit
  /// is over.
  public typealias Attempt = (_ standby: Link?) async -> SessionEnd?

  let rule: ReconnectRule
  /// Waits between tries; the clock's sleep outside tests.
  let pause: (Duration) async throws -> Void
  /// The time now, from any fixed point.
  let now: () -> Duration

  /// Creates the loop.
  ///
  /// - Parameters:
  ///   - rule: When a dropped link is tried again.
  ///   - pause: Waits between tries.
  ///   - now: The time now, from any fixed point.
  public init(rule: ReconnectRule, pause: @escaping (Duration) async throws -> Void, now: @escaping () -> Duration) {
    self.rule = rule
    self.pause = pause
    self.now = now
  }

  /// Connects until the rule ends the visit.
  ///
  /// - Parameters:
  ///   - isCurrent: Whether the visit is still the one shown.
  ///   - attempt: One session.
  ///   - watched: What the visit showed when the link ended, if the Mac had let this one in.
  ///   - pausing: Called as a session that was let in ends and the visit goes on, handed over or before a wait to try
  ///     again, with what the visit showed, while it is current: its picture pauses until the next session draws.
  /// - Returns: How the visit ended, or nil when it stopped being current or was cancelled.
  public func run(
    isCurrent: () -> Bool,
    attempt: Attempt,
    watched: () -> Watching?,
    pausing: (Watching) -> Void
  ) async -> ViewerEnding? {
    var droppedAt: Duration?
    var tries = 0
    var standby: Link?
    // Held from an end that follows Screen Recording off there until a connection lasts: a try that lands on the copy
    // still quitting there gets its goodbye, on a session that never knew the picture was off, and that is no Stop.
    var reopening = false
    // Goodbyes from connections that got in since. More is a Mac turning this one away after a Stop there: it holds a
    // Stop for two minutes from the click, so tries for two minutes from the drop would get back in at the end.
    var goodbyes = 0
    while isCurrent(), !Task.isCancelled {
      let attempted = await attempt(standby.take())
      guard let end = attempted, isCurrent() else {
        Self.discard(standbyOf: attempted)
        return nil
      }
      let at = now()
      let wasIn = watched()
      let (ended, inFor, givenUp): (LinkError, Duration?, Bool)
      switch end {
      case .handedOver(let link, let lasted):
        // A session that lasted starts the two minutes afresh; one handed over at once counts as a drop, so a path
        // where every standby connects but goes silent again can't hand over for ever.
        if lasted >= Self.settled {
          (droppedAt, tries, reopening, goodbyes) = (nil, 0, false, 0)
        } else if let since = droppedAt, at - since >= rule.lasting {
          link.discard()
          return .cantReach(afterDrop: true)
        } else {
          droppedAt = droppedAt ?? at
        }
        // A standby connects only once the Mac let this one in, so there is always a picture to pause.
        if let wasIn {
          pausing(wasIn)
        }
        standby = link
        continue
      case .givenUp(let lasted):
        (ended, inFor, givenUp) = (.closed, lasted, true)
      case .ended(let error, let lasted):
        (ended, inFor, givenUp) = (error, lasted, false)
      }
      let stayed = (inFor ?? .zero) >= Self.settled
      if stayed || wasIn != nil && droppedAt == nil {
        droppedAt = at
        tries = 0
      }
      if stayed {
        reopening = false
        goodbyes = 0
      }
      if ReconnectRule.reopens(wasIn) {
        reopening = true
      } else if inFor != nil, wasIn?.ended == true {
        goodbyes += 1
      }
      let since = droppedAt.map { at - $0 } ?? .zero
      let step = rule.next(
        after: ended,
        wasIn: wasIn != nil,
        stopped: wasIn?.ended == true,
        reopening: reopening && goodbyes <= Self.quittingGoodbyes,
        since: since,
        tries: tries,
        givenUp: givenUp
      )
      tries += 1
      switch step {
      case .end(let ending):
        return ending
      case .retry(let after):
        // The rule tries again only after the Mac let this one in, so there is always a picture to pause.
        if let wasIn {
          pausing(wasIn)
        }
        guard (try? await pause(after)) != nil, isCurrent() else {
          return nil
        }
      }
    }
    standby?.discard()
    return nil
  }

  // A standby a visit no longer goes on with is let go, unless the other Mac ended it.
  private static func discard(standbyOf end: SessionEnd?) {
    if case .handedOver(let link, _) = end {
      link.discard()
    }
  }
}
