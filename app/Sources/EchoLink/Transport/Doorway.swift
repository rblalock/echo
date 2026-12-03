import Synchronization

/// The connections in but not yet let in: a paired Mac before its welcome, a new one before its request reaches the
/// person. Past `room` of them, the one that has waited longest is turned away, so a crowd can't hold the shared Mac
/// and can't keep a real Mac out either: it would have to arrive faster than one gets in. A class, as its `Mutex`
/// can't be copied.
final class Doorway: Sendable {
  private struct Waiting {
    let ticket: Int
    let turnAway: @Sendable () -> Void
  }

  private struct State {
    var next = 0
    var waiting: [Waiting] = []
  }

  /// How many connections may wait at once: a viewer, its reconnect and a few Macs' panels asking at once fit with
  /// room to spare.
  static let room = 8

  private let room: Int
  private let state = Mutex(State())

  /// A doorway with room for `room` connections not yet let in.
  ///
  /// - Parameter room: How many may wait at once.
  init(room: Int = Doorway.room) {
    self.room = room
  }

  /// Counts a new connection; when that makes too many, the one waiting longest is turned away.
  ///
  /// - Parameter turnAway: Ends this connection, if it is ever the one turned away.
  /// - Returns: Its ticket, for ``leave(_:)``.
  func enter(turnAway: @escaping @Sendable () -> Void) -> Int {
    let (ticket, turned) = state.withLock { state in
      let ticket = state.next
      state.next += 1
      state.waiting.append(Waiting(ticket: ticket, turnAway: turnAway))
      let turned = state.waiting.count > room ? state.waiting.removeFirst().turnAway : nil
      return (ticket, turned)
    }
    turned?()
    return ticket
  }

  /// The connection was let in, or ended: it no longer counts. Calling it again does nothing.
  ///
  /// - Parameter ticket: Its ticket.
  func leave(_ ticket: Int) {
    state.withLock { state in
      state.waiting.removeAll { $0.ticket == ticket }
    }
  }
}
