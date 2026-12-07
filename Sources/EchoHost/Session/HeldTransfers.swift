import EchoLink
import EchoWire

/// What this Mac keeps, one way, of transfers whose stream ended before their last word, for the same Mac to take up
/// on a later stream: at most one for each Mac, kept for ``holds`` from when it was handed over, and only for the offer
/// it began with. A transfer that starts that way from that Mac drops the one kept, and Stop or Forget drops it and the
/// one under way, so what that session hands over later is thrown away; once sharing stops, nothing is kept.
actor HeldTransfers<Held: Sendable> {
  /// What a session gets when a transfer starts, to say how it ended: only the newest transfer that way from its Mac
  /// may be kept, so one handed over after a newer began, or after Stop, is thrown away.
  struct Ticket: Sendable {
    fileprivate let key: KeyHash
    fileprivate let count: UInt64
  }

  // One kept transfer, the offer it began with, and the wait that throws it away.
  private struct Kept {
    let offer: FileOffer
    let held: Held
    let expiry: Task<Void, Never>
  }

  // One Mac's transfers that way: how many began, whether one is under way, what is kept, and who waits for it, by a
  // number each.
  private struct Slot {
    var count: UInt64 = 0
    var underWay = false
    var kept: Kept?
    var waiting: [Int: AsyncStream<Void>.Continuation] = [:]
  }

  /// How long a transfer is kept: the viewer's two minutes of tries, plus the five seconds of silence after which it
  /// gives a link up, as this Mac may see the session end that much sooner than the viewer starts trying.
  static var holds: Duration { .seconds(125) }
  /// How long a resume waits for a session still ending to hand its transfer over: the session is ended only as the
  /// next is let in, and tells its viewer goodbye within half a second; five seconds, the patience a new stream is
  /// given, covers a slow stop. A drop that arrived is handed over once it is placed, so a placement slower than that
  /// is refused as gone, and the viewer sends it again.
  static var settling: Duration { .seconds(5) }

  /// Whether nothing is kept or under way, for any Mac.
  var isEmpty: Bool {
    slots.values.allSatisfy { $0.kept == nil && !$0.underWay }
  }

  private let pause: @Sendable (Duration) async throws -> Void
  private let discard: @Sendable (Held) -> Void
  private var slots: [KeyHash: Slot] = [:]
  private var waiters = 0
  private var closed = false

  /// Keeps nothing yet.
  ///
  /// - Parameters:
  ///   - pause: Waits out ``holds`` and ``settling``; the service's clock.
  ///   - discard: Throws a kept transfer away.
  init(
    pause: @escaping @Sendable (Duration) async throws -> Void,
    discard: @escaping @Sendable (Held) -> Void = { _ in }
  ) {
    self.pause = pause
    self.discard = discard
  }

  /// A transfer that way from this Mac starts: what was kept from before is thrown away.
  ///
  /// - Parameter key: The Mac's key.
  /// - Returns: The ticket its end is handed over with.
  func begin(_ key: KeyHash) -> Ticket {
    var slot = slots[key] ?? Slot()
    slot.kept.map(throwAway)
    slot.kept = nil
    slot.count += 1
    slot.underWay = true
    slots[key] = slot
    return Ticket(key: key, count: slot.count)
  }

  /// Takes up the transfer kept for this Mac when it began with this offer, waiting at most ``settling`` for one still
  /// under way to be handed over.
  ///
  /// - Parameters:
  ///   - key: The Mac's key.
  ///   - offer: The offer the resume carries.
  /// - Returns: What was kept, now under way again, and the ticket its end is handed over with; nil when nothing that
  ///   began with this offer is kept.
  func take(_ key: KeyHash, offer: FileOffer) async -> (held: Held, ticket: Ticket)? {
    if slots[key]?.underWay == true {
      await settled(key)
    }
    guard var slot = slots[key], !slot.underWay, let kept = slot.kept, kept.offer == offer else {
      return nil
    }
    kept.expiry.cancel()
    slot.kept = nil
    slot.count += 1
    slot.underWay = true
    slots[key] = slot
    return (kept.held, Ticket(key: key, count: slot.count))
  }

  /// A transfer that began with a ticket ended: what is left of it is kept, when it is still the newest that way from
  /// its Mac and sharing goes on; else thrown away.
  ///
  /// - Parameters:
  ///   - ticket: Its ticket.
  ///   - kept: What is left of it to take up, and the offer it began with; nil when nothing is.
  func end(_ ticket: Ticket, keeping kept: (held: Held, offer: FileOffer)?) {
    guard var slot = slots[ticket.key], slot.count == ticket.count, !closed else {
      kept.map { discard($0.held) }
      return
    }
    slot.underWay = false
    settle(&slot)
    if let kept {
      let count = ticket.count
      // Unstructured: throws the transfer away once its time is up, unless it was taken up or dropped first, which
      // cancels it.
      let expiry = Task { [pause] in
        guard (try? await pause(Self.holds)) != nil else {
          return
        }
        self.expire(ticket.key, count)
      }
      slot.kept = Kept(offer: kept.offer, held: kept.held, expiry: expiry)
    }
    slots[ticket.key] = slot
  }

  /// Stop or Forget for this Mac: what it left is thrown away, and so is what the session ended now hands over.
  ///
  /// - Parameter key: The Mac's key.
  func drop(_ key: KeyHash) {
    guard var slot = slots[key] else {
      return
    }
    slot.kept.map(throwAway)
    slot.kept = nil
    slot.count += 1
    slot.underWay = false
    settle(&slot)
    slots[key] = slot
  }

  /// Sharing stopped: everything kept is thrown away, and nothing more is.
  func close() {
    closed = true
    for key in slots.keys {
      drop(key)
    }
  }

  private func expire(_ key: KeyHash, _ count: UInt64) {
    guard let kept = slots[key]?.kept, slots[key]?.count == count else {
      return
    }
    discard(kept.held)
    slots[key]?.kept = nil
  }

  // Those waiting for the transfer under way to be handed over go on.
  private func settle(_ slot: inout Slot) {
    for waiting in slot.waiting.values {
      waiting.finish()
    }
    slot.waiting = [:]
  }

  // Returns once the transfer under way for this Mac was handed over, or ``settling`` has passed.
  private func settled(_ key: KeyHash) async {
    let (settles, settle) = AsyncStream<Void>.makeStream()
    waiters += 1
    let waiter = waiters
    slots[key]?.waiting[waiter] = settle
    let pause = pause
    await withTaskGroup(of: Void.self) { group in
      group.addTask {
        for await _ in settles {}
      }
      group.addTask {
        try? await pause(Self.settling)
      }
      await group.next()
      group.cancelAll()
    }
    slots[key]?.waiting[waiter] = nil
  }

  private func throwAway(_ kept: Kept) {
    kept.expiry.cancel()
    discard(kept.held)
  }
}
