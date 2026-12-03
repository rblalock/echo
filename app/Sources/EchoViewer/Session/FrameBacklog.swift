import Synchronization

/// How many frames arrived and aren't yet decoded: while two or more wait behind one, it is decoded but not drawn, so
/// a burst after a stall drains at once and the screen shows the newest picture. Frames that arrive in pairs, as Wi-Fi
/// delivers them, are both drawn, a refresh apart, rather than every other one skipped. A class, as its `Mutex` can't
/// be copied.
final class FrameBacklog: Sendable {
  // Frames waiting behind one that make a backlog: a stall's, not a pair the network delivered together.
  private static let backlog = 2

  private let waiting = Mutex(0)

  /// A frame arrived.
  func arrived() {
    waiting.withLock { $0 += 1 }
  }

  /// A frame is being shown.
  ///
  /// - Returns: Whether it is drawn: not when two or more newer ones wait.
  func take() -> Bool {
    waiting.withLock { waiting in
      waiting = max(0, waiting - 1)
      return waiting < Self.backlog
    }
  }
}
