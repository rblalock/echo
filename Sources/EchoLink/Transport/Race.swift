import Synchronization

/// The first of several outcomes, handed to one waiter: whichever comes first wins, the rest are ignored, and the
/// waiter never waits for the losers to stop. Settling before the waiter arrives is kept for it.
final class Race<Value: Sendable>: Sendable {
  private struct State {
    var waiting: CheckedContinuation<Value, Never>?
    var settled: Value?
    var done = false
    var losers: [@Sendable () -> Void] = []
  }

  private let state = Mutex(State())

  /// Waits for the first outcome.
  ///
  /// - Parameter waiting: Resumed once, with the first outcome.
  func wait(_ waiting: CheckedContinuation<Value, Never>) {
    let settled = state.withLock { state -> Value? in
      guard let settled = state.settled else {
        state.waiting = waiting
        return nil
      }
      return settled
    }
    if let settled {
      waiting.resume(returning: settled)
    }
  }

  /// Something to stop once an outcome is in, such as the task that lost.
  ///
  /// - Parameter stop: Called once, at once if the race is already won.
  func onSettle(_ stop: @escaping @Sendable () -> Void) {
    let now = state.withLock { state -> Bool in
      guard !state.done else {
        return true
      }
      state.losers.append(stop)
      return false
    }
    if now {
      stop()
    }
  }

  /// Offers an outcome; only the first counts.
  ///
  /// - Parameter value: The outcome.
  /// - Returns: Whether it was the first.
  @discardableResult
  func settle(_ value: Value) -> Bool {
    let won = state.withLock { state -> (CheckedContinuation<Value, Never>?, [@Sendable () -> Void])? in
      guard !state.done else {
        return nil
      }
      state.done = true
      state.settled = value
      defer {
        state.waiting = nil
        state.losers = []
      }
      return (state.waiting, state.losers)
    }
    guard let (waiting, losers) = won else {
      return false
    }
    waiting?.resume(returning: value)
    for stop in losers {
      stop()
    }
    return true
  }
}
