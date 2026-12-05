import EchoWire
import Synchronization

/// The input waiting to go to the shared Mac, in order. A pointer move still waiting is replaced by a newer one, so a
/// stalled link never replays a trail of old positions; keys, clicks, scrolls and acknowledgements are never merged
/// or skipped. A class, as its `Mutex` can't be copied.
final class InputOutbox: Sendable {
  private struct State {
    var waiting: [InputMessage] = []
    var reader: CheckedContinuation<InputMessage?, Never>?
    var closed = false
  }

  private let state = Mutex(State())

  /// Queues a message.
  ///
  /// - Parameter message: The message.
  func put(_ message: InputMessage) {
    let reader = state.withLock { state -> CheckedContinuation<InputMessage?, Never>? in
      guard !state.closed else {
        return nil
      }
      if let reader = state.reader {
        state.reader = nil
        return reader
      }
      if case .pointer = message, let waiting = Self.lastPointer(in: state.waiting) {
        state.waiting[waiting] = message
      } else {
        state.waiting.append(message)
      }
      return nil
    }
    reader?.resume(returning: message)
  }

  /// Drops whatever waits and queues `message` alone, so it goes before anything put after it.
  ///
  /// - Parameter message: The message.
  func replaceWaiting(with message: InputMessage) {
    let reader = state.withLock { state -> CheckedContinuation<InputMessage?, Never>? in
      guard !state.closed else {
        return nil
      }
      state.waiting = []
      guard let reader = state.reader else {
        state.waiting = [message]
        return nil
      }
      state.reader = nil
      return reader
    }
    reader?.resume(returning: message)
  }

  // The waiting pointer move a newer one replaces: the last message but acknowledgements, if it is a move. Anything
  // else after it, a key or a click, keeps it, as it happened first.
  private static func lastPointer(in waiting: [InputMessage]) -> Int? {
    guard let last = waiting.lastIndex(where: { if case .frameAck = $0 { false } else { true } }),
      case .pointer = waiting[last]
    else {
      return nil
    }
    return last
  }

  /// The next message, or nil once closed or cancelled.
  func next() async -> InputMessage? {
    await withTaskCancellationHandler {
      await withCheckedContinuation { (continuation: CheckedContinuation<InputMessage?, Never>) in
        let ready: InputMessage?? = state.withLock { state in
          if !state.waiting.isEmpty {
            return .some(state.waiting.removeFirst())
          }
          if state.closed || Task.isCancelled {
            return .some(nil)
          }
          state.reader = continuation
          return nil
        }
        if let ready {
          continuation.resume(returning: ready)
        }
      }
    } onCancel: {
      close()
    }
  }

  /// Ends the outbox; a waiting ``next()`` returns nil.
  func close() {
    let reader = state.withLock { state in
      state.closed = true
      defer { state.reader = nil }
      return state.reader
    }
    reader?.resume(returning: nil)
  }
}
