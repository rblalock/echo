import EchoLink
import Foundation
import Synchronization

/// Messages from one end of an in-memory lane to the other, in order. A class, because its `Mutex` can't be copied.
///
/// A waiting take that is cancelled ends the lane, both ways, as a cancelled receive ends a QUIC stream, so tests catch
/// a lane read in a task that gets cancelled before something more is sent on it.
final class MemoryPipe: Sendable {
  private struct State {
    var waiting: [Data] = []
    var reader: CheckedContinuation<Void, Never>?
    var closed = false
    // The sending end said it sends no more: what waits is still read, then the reader hears the end.
    var finished = false
  }

  private let state = Mutex(State())

  func put(_ message: Data) throws(LinkError) {
    let reader = try state.withLock { (state) throws(LinkError) -> CheckedContinuation<Void, Never>? in
      guard !state.closed, !state.finished else {
        throw .closed
      }
      state.waiting.append(message)
      defer { state.reader = nil }
      return state.reader
    }
    reader?.resume()
  }

  /// The next message.
  ///
  /// - Parameter cancelled: Called if the take is cancelled while waiting; the lane ends.
  /// - Returns: The message.
  /// - Throws: ``LinkError/closed`` once the pipe is closed or finished.
  func take(cancelled: @escaping @Sendable () -> Void) async throws(LinkError) -> Data {
    guard let message = try await next(cancelled: cancelled) else {
      throw .closed
    }
    return message
  }

  /// The next message, or nil once the sending end finished and everything before was read.
  ///
  /// - Parameter cancelled: Called if the wait is cancelled; the lane ends.
  /// - Returns: The message, or nil at the end.
  /// - Throws: ``LinkError/closed`` once the pipe is closed.
  func next(cancelled: @escaping @Sendable () -> Void) async throws(LinkError) -> Data? {
    while true {
      let ready = try state.withLock { (state) throws(LinkError) -> Data?? in
        if !state.waiting.isEmpty {
          return .some(state.waiting.removeFirst())
        }
        guard !state.closed else {
          throw .closed
        }
        return state.finished ? .some(nil) : nil
      }
      if let ready {
        return ready
      }
      await withTaskCancellationHandler {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
          let now = state.withLock { state in
            guard state.waiting.isEmpty, !state.closed, !state.finished, !Task.isCancelled else {
              return true
            }
            state.reader = continuation
            return false
          }
          if now {
            continuation.resume()
          }
        }
      } onCancel: {
        cancelled()
      }
    }
  }

  /// The sending end sends no more.
  func finish() {
    state.withLock { $0.finished = true }
    let reader = takeReader()
    reader?.resume()
  }

  func close() {
    state.withLock { $0.closed = true }
    let reader = takeReader()
    reader?.resume()
  }

  private func takeReader() -> CheckedContinuation<Void, Never>? {
    state.withLock { state in
      defer { state.reader = nil }
      return state.reader
    }
  }
}
