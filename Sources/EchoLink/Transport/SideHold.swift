import Synchronization

/// A side stream's QUIC stream while it is in use, and then let go the one way that is safe, as soon as it can be.
///
/// Network grants the viewer a new stream only as the accepting side lets go of an earlier one, so a side stream that
/// is kept after its transfer stops every later transfer at the eighth. But on macOS 26.2 Network traps when the last
/// reference to a stream goes after its connection ended, as `EndedConnections` says, and a side stream meets that
/// easily: a viewer that quits mid-transfer is enough (reproduced twelve times on 2026-12-04). So a stream is let go
/// only while its connection is alive, and one whose connection has ended is kept for good. A side stream reaches its
/// stream only here, and only while a send or a receive runs, so its owner's ``release()``, or its last copy going,
/// decides once nothing else holds the stream: a send outlives a cancelled caller, and one that ended after the
/// connection did would otherwise let the stream go then. A class, as its `Mutex` can't be copied and its going
/// decides too. Generic over the stream so the rule is tested without a connection.
final class SideHold<Stream: Sendable>: Sendable {
  private struct State {
    var stream: Stream?
    // This Mac ended its direction.
    var finished = false
    // The other Mac ended its direction.
    var heardEnd = false
    // Sends and receives running now, each with the stream.
    var lent = 0
    // Its owner is done with it: nothing more is lent, and it is decided once the last loan is back.
    var releasing = false
  }

  private let state: Mutex<State>
  private let alive: @Sendable () -> Bool
  /// Fires once the stream has been let go, or kept for good.
  let released = Ending()

  /// Holds a stream.
  ///
  /// - Parameters:
  ///   - stream: The stream, past its lane byte.
  ///   - alive: Whether its connection is still up.
  init(_ stream: Stream, alive: @escaping @Sendable () -> Bool) {
    state = Mutex(State(stream: stream))
    self.alive = alive
  }

  deinit {
    release()
  }

  /// Whether this Mac ended its direction.
  var isFinished: Bool {
    state.withLock { $0.finished }
  }

  /// Whether the other Mac ended its direction.
  var hasHeardEnd: Bool {
    state.withLock { $0.heardEnd }
  }

  /// Runs `work` with the stream, which isn't let go until it returns.
  ///
  /// - Parameter work: A send or a receive.
  /// - Returns: What `work` returned, or nil, without running it, once the stream is being let go.
  func lending<Value>(_ work: (Stream) async -> Value) async -> Value? {
    let value = await lent(work)
    if value != nil {
      giveBack()
    }
    return value
  }

  /// Marks this Mac's direction ended.
  ///
  /// - Returns: Whether it hadn't been, so the caller is the one to end it.
  func finishing() -> Bool {
    state.withLock { state in
      defer { state.finished = true }
      return !state.finished
    }
  }

  /// Marks the other Mac's direction ended.
  func heardEnd() {
    state.withLock { $0.heardEnd = true }
  }

  /// Lets the stream go while its connection is alive, or keeps it for good once that has ended, as soon as no send
  /// or receive has it. Once only.
  func release() {
    let stream = state.withLock { state -> Stream? in
      state.releasing = true
      return state.lent == 0 ? state.stream.take() : nil
    }
    decide(stream)
  }

  // A function of its own, so the stream it lends is let go before the loan is given back.
  private func lent<Value>(_ work: (Stream) async -> Value) async -> Value? {
    let stream = state.withLock { state -> Stream? in
      guard !state.releasing, let stream = state.stream else {
        return nil
      }
      state.lent += 1
      return stream
    }
    guard let stream else {
      return nil
    }
    return await work(stream)
  }

  private func giveBack() {
    let stream = state.withLock { state -> Stream? in
      state.lent -= 1
      return state.releasing && state.lent == 0 ? state.stream.take() : nil
    }
    decide(stream)
  }

  private func decide(_ stream: Stream?) {
    guard let stream else {
      return
    }
    if !alive() {
      EndedConnections.keep(stream)
    }
    released.finish()
  }
}
