import EchoWire
import Synchronization

/// The side streams the other Mac opens, handed to the session once it takes them. One that arrives before that, or
/// after the session stopped taking them, is ended at once. A class, as its `Mutex` can't be copied.
package final class SideArrivals: Sendable {
  private enum Phase {
    case waiting
    case taking(AsyncStream<SideStream<FileMessage>>.Continuation)
    case over
  }

  private let phase = Mutex(Phase.waiting)

  /// Nothing taken yet.
  package init() {}

  /// Hands a stream the other Mac opened to the session.
  ///
  /// - Parameter stream: The stream.
  /// - Returns: Whether the session took it; when not, the caller ends it.
  package func offer(_ stream: SideStream<FileMessage>) -> Bool {
    phase.withLock { phase in
      guard case .taking(let taking) = phase, case .enqueued = taking.yield(stream) else {
        return false
      }
      return true
    }
  }

  /// The streams the other Mac opens from now on, until the session stops reading them. Only the first call gets them;
  /// a later one ends at once.
  ///
  /// - Returns: The streams.
  package func take() -> AsyncStream<SideStream<FileMessage>> {
    let (streams, taking) = AsyncStream<SideStream<FileMessage>>.makeStream()
    let taken = phase.withLock { phase in
      guard case .waiting = phase else {
        return false
      }
      phase = .taking(taking)
      return true
    }
    guard taken else {
      taking.finish()
      return streams
    }
    taking.onTermination = { [weak self] _ in
      self?.close()
    }
    return streams
  }

  /// No more are taken: the session is over.
  package func close() {
    let taking = phase.withLock { phase -> AsyncStream<SideStream<FileMessage>>.Continuation? in
      defer { phase = .over }
      guard case .taking(let taking) = phase else {
        return nil
      }
      return taking
    }
    taking?.finish()
  }
}
