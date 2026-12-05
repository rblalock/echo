import Synchronization

/// A clock that moves only when a test advances it.
public final class ManualClock: Clock, Sendable {
  /// A moment on the clock.
  public struct Instant: InstantProtocol {
    let offset: Duration

    /// The moment `duration` later.
    public func advanced(by duration: Duration) -> Instant {
      Instant(offset: offset + duration)
    }

    /// The time from this moment to `other`.
    public func duration(to other: Instant) -> Duration {
      other.offset - offset
    }

    /// Whether `left` comes first.
    public static func < (left: Instant, right: Instant) -> Bool {
      left.offset < right.offset
    }
  }

  private struct Sleeper {
    let until: Instant
    let wake: CheckedContinuation<Void, any Error>
  }

  private let state = Mutex((now: Instant(offset: .zero), sleepers: [Int: Sleeper](), next: 0))

  /// A clock at zero.
  public init() {}

  /// A pause on a clock of its own that nobody moves: a deadline that never comes, without the real clock. It ends
  /// only when its task is cancelled, and no two pauses share a clock.
  public static let never: @Sendable (Duration) async throws -> Void = { duration in
    let clock = ManualClock()
    try await clock.sleep(for: duration)
  }

  /// The current moment.
  public var now: Instant {
    state.withLock { $0.now }
  }

  /// Exact: the clock only moves when told.
  public var minimumResolution: Duration {
    .zero
  }

  /// How many tasks sleep on it now.
  public var sleeping: Int {
    state.withLock { $0.sleepers.count }
  }

  /// Waits until the clock is advanced to `deadline`, or the task is cancelled.
  public func sleep(until deadline: Instant, tolerance: Duration?) async throws {
    let id = state.withLock { state in
      defer { state.next += 1 }
      return state.next
    }
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (wake: CheckedContinuation<Void, any Error>) in
        let now = state.withLock { state in
          guard deadline > state.now, !Task.isCancelled else {
            return true
          }
          state.sleepers[id] = Sleeper(until: deadline, wake: wake)
          return false
        }
        if now {
          Task.isCancelled ? wake.resume(throwing: CancellationError()) : wake.resume()
        }
      }
    } onCancel: {
      let sleeper = state.withLock { $0.sleepers.removeValue(forKey: id) }
      sleeper?.wake.resume(throwing: CancellationError())
    }
  }

  /// Moves the clock on, waking every sleeper whose time has come.
  public func advance(by duration: Duration) {
    let due = state.withLock { state in
      state.now = state.now.advanced(by: duration)
      let now = state.now
      let due = state.sleepers.filter { $0.value.until <= now }
      for id in due.keys {
        state.sleepers.removeValue(forKey: id)
      }
      return due.values.map(\.wake)
    }
    for wake in due {
      wake.resume()
    }
  }
}
