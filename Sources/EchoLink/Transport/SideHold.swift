import Synchronization

/// A side stream's QUIC stream while a send or a receive runs on it, then settled once, by the rule of the Mac holding
/// it, as soon as its owner is done and nothing runs on it.
///
/// On macOS 26.2 a QUIC stream's last reference going cancels it, and the cancel reads the stream's own metadata, which
/// traps when the stream itself is no longer connected, whatever its connection's state: a viewer that reset its
/// streams mid-drop, 4 ms before its connection closed, crashed the shared Mac that let one of them go (2026-12-05).
/// So the shared Mac, which can't tell when the viewer resets a stream, keeps every stream the viewer opens from the
/// moment it arrives (``accepted(_:grant:)``); Network grants the viewer a new stream only as an earlier one is let
/// go, so the shared Mac grants the next itself as each transfer ends. The viewer, whose own streams have never
/// trapped, lets one go only while the stream and its connection are both still up, and keeps it for good otherwise
/// (``opened(_:alive:)``). A class, as its `Mutex` can't be copied and its going settles too. Generic over the stream
/// so the rules are tested without a connection.
final class SideHold<Stream: Sendable>: Sendable {
  private struct State {
    var stream: Stream?
    // This Mac ended its direction.
    var finished = false
    // The other Mac ended its direction.
    var heardEnd = false
    // Sends and receives running now, each with the stream.
    var lent = 0
    // Its owner is done with it: nothing more is lent, and it is settled once the last loan is back.
    var releasing = false
  }

  private let state: Mutex<State>
  private let settle: @Sendable (Stream) -> Void
  /// Fires once the stream has been settled.
  let released = Ending()

  /// Holds a stream, to be settled by `settle` once.
  ///
  /// - Parameters:
  ///   - stream: The stream, past its lane byte.
  ///   - settle: What becomes of the stream once nothing runs on it: kept, or let go as it returns.
  init(_ stream: Stream, settle: @escaping @Sendable (Stream) -> Void) {
    state = Mutex(State(stream: stream))
    self.settle = settle
  }

  deinit {
    release()
  }

  /// Holds a stream the viewer opened, on the shared Mac: kept for good from now, so neither a cancelled read nor its
  /// last copy going can ever let it go, and the viewer granted one stream more once it is settled.
  ///
  /// - Parameters:
  ///   - stream: The stream.
  ///   - grant: Lets the viewer open one more stream.
  /// - Returns: The hold.
  static func accepted(_ stream: Stream, grant: @escaping @Sendable () -> Void) -> SideHold {
    EndedConnections.keep(stream)
    return SideHold(stream) { _ in grant() }
  }

  /// Holds a stream this Mac opened, on the viewer: let go as it is settled while it is still up, and kept for good
  /// otherwise.
  ///
  /// - Parameters:
  ///   - stream: The stream.
  ///   - alive: Whether the stream and its connection are both still up, asked of the stream as it is settled.
  /// - Returns: The hold.
  static func opened(_ stream: Stream, alive: @escaping @Sendable (Stream) -> Bool) -> SideHold {
    SideHold(stream) { stream in
      if !alive(stream) {
        EndedConnections.keep(stream)
      }
    }
  }

  /// Whether this Mac ended its direction.
  var isFinished: Bool {
    state.withLock { $0.finished }
  }

  /// Whether the other Mac ended its direction.
  var hasHeardEnd: Bool {
    state.withLock { $0.heardEnd }
  }

  /// Runs `work` with the stream, which isn't settled until it returns.
  ///
  /// - Parameter work: A send or a receive.
  /// - Returns: What `work` returned, or nil, without running it, once the stream is being settled.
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

  /// Settles the stream as soon as no send or receive has it. Once only.
  func release() {
    let stream = state.withLock { state -> Stream? in
      state.releasing = true
      return state.lent == 0 ? state.stream.take() : nil
    }
    settled(stream)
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
    settled(stream)
  }

  private func settled(_ stream: Stream?) {
    guard let stream else {
      return
    }
    settle(stream)
    released.finish()
  }
}
