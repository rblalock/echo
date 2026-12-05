#if DEBUG
  import Synchronization

  /// A stall made on purpose, in debug builds only: a hold on the links made so far, whose three lanes then carry
  /// nothing either way. It is a hold above QUIC, which goes on receiving and acknowledging underneath, so what QUIC
  /// believes of the path doesn't move: a real stall, with its loss recovery, is made with a relay that drops packets.
  /// A send waits before it goes and a message that arrived waits before it is read, so the lanes go on whole once
  /// released; a session that gives up meanwhile stops waiting. A link made during a hold isn't held, as a fresh
  /// connection on a stalled path connects at once. Side streams are left alone. A class, as its `Mutex` can't be
  /// copied.
  package final class LinkFault: Sendable {
    private struct State {
      var links = 0
      // Links numbered below this are held.
      var holding = 0
      var waiting: [Int: CheckedContinuation<Bool, Never>] = [:]
      var next = 0
    }

    private let state = Mutex(State())

    /// A fault holding nothing yet.
    package init() {}

    /// Holds every link made so far until ``release()``.
    package func hold() {
      state.withLock { $0.holding = $0.links }
    }

    /// Lets every held link go on.
    package func release() {
      let waiting = state.withLock { state in
        state.holding = 0
        let waiting = state.waiting
        state.waiting = [:]
        return waiting.values
      }
      for continuation in waiting {
        continuation.resume(returning: true)
      }
    }

    /// How many sends and receives wait on a hold now.
    package var parked: Int {
      state.withLock { $0.waiting.count }
    }

    /// A number for a new link, which a later hold holds.
    func number() -> Int {
      state.withLock { state in
        defer { state.links += 1 }
        return state.links
      }
    }

    /// Returns at once while the link isn't held, else once released.
    ///
    /// - Parameter link: The link's number.
    /// - Throws: ``LinkError/closed`` when the task waiting is cancelled first.
    func pass(_ link: Int) async throws(LinkError) {
      guard state.withLock({ link < $0.holding }) else {
        return
      }
      let id = state.withLock { state in
        defer { state.next += 1 }
        return state.next
      }
      let goes = await withTaskCancellationHandler {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
          let now: Bool? = state.withLock { state in
            guard link < state.holding else {
              return true
            }
            guard !Task.isCancelled else {
              return false
            }
            state.waiting[id] = continuation
            return nil
          }
          if let now {
            continuation.resume(returning: now)
          }
        }
      } onCancel: {
        let continuation = state.withLock { $0.waiting.removeValue(forKey: id) }
        continuation?.resume(returning: false)
      }
      guard goes else {
        throw .closed
      }
    }
  }
#endif
