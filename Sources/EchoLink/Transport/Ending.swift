import Synchronization

/// Fires once, when a connection ends; everyone waiting then returns. A class, as its `Mutex` can't be copied.
package final class Ending: Sendable {
  private struct State {
    var ended = false
    var waiting: [Int: CheckedContinuation<Void, Never>] = [:]
    var next = 0
  }

  private let state = Mutex(State())

  /// A connection not yet ended.
  package init() {}

  /// Whether the connection has ended.
  package var hasEnded: Bool {
    state.withLock { $0.ended }
  }

  /// Marks the connection ended.
  package func finish() {
    let waiting = state.withLock { state in
      state.ended = true
      defer { state.waiting.removeAll() }
      return Array(state.waiting.values)
    }
    for continuation in waiting {
      continuation.resume()
    }
  }

  /// Returns once the connection has ended, or this task is cancelled.
  func wait() async {
    let id = state.withLock { state in
      defer { state.next += 1 }
      return state.next
    }
    await withTaskCancellationHandler {
      await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        let now = state.withLock { state in
          guard !state.ended, !Task.isCancelled else {
            return true
          }
          state.waiting[id] = continuation
          return false
        }
        if now {
          continuation.resume()
        }
      }
    } onCancel: {
      let continuation = state.withLock { $0.waiting.removeValue(forKey: id) }
      continuation?.resume()
    }
  }
}
