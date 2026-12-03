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
    var reader: CheckedContinuation<Data?, Never>?
    var closed = false
  }

  private let state = Mutex(State())

  func put(_ message: Data) throws(LinkError) {
    let reader = try state.withLock { (state) throws(LinkError) -> CheckedContinuation<Data?, Never>? in
      guard !state.closed else {
        throw .closed
      }
      guard let reader = state.reader else {
        state.waiting.append(message)
        return nil
      }
      state.reader = nil
      return reader
    }
    reader?.resume(returning: message)
  }

  /// The next message, or nil once closed.
  ///
  /// - Parameter cancelled: Called if the take is cancelled while waiting; the lane ends.
  /// - Returns: The message.
  /// - Throws: ``LinkError/closed`` once the pipe is closed.
  func take(cancelled: @escaping @Sendable () -> Void) async throws(LinkError) -> Data {
    let message = await withTaskCancellationHandler {
      await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
        let ready: Data?? = state.withLock { state in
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
      cancelled()
    }
    guard let message else {
      throw .closed
    }
    return message
  }

  func close() {
    state.withLock { $0.closed = true }
    let reader = takeReader()
    reader?.resume(returning: nil)
  }

  private func takeReader() -> CheckedContinuation<Data?, Never>? {
    state.withLock { state in
      defer { state.reader = nil }
      return state.reader
    }
  }
}
