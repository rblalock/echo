import Synchronization

/// Whether a session's input is posted now: set once a second by the session's Accessibility check, read for every
/// event without asking macOS again, and withdrawn for good when the session is ended from this Mac. It also follows
/// the lock, for files dropped. A class, as its `Mutex` can't be copied.
final class InputGate: Sendable {
  private let state: Mutex<(allowed: Bool, withdrawn: Bool, locked: Bool)>

  /// Creates the gate.
  ///
  /// - Parameter allowed: Whether input is posted to begin with.
  init(_ allowed: Bool) {
    state = Mutex((allowed, false, false))
  }

  /// Whether the screen is locked.
  var isLocked: Bool {
    state.withLock { $0.locked }
  }

  /// The screen locked or unlocked.
  ///
  /// - Parameter locked: Whether it is locked.
  func lock(_ locked: Bool) {
    state.withLock { $0.locked = locked }
  }

  /// Whether input is posted.
  var isAllowed: Bool {
    state.withLock { $0.allowed && !$0.withdrawn }
  }

  /// Changes it; once withdrawn, input stays shut whatever is set.
  ///
  /// - Parameter allowed: Whether input is posted.
  func set(_ allowed: Bool) {
    state.withLock { $0.allowed = allowed }
  }

  /// Whether the session was ended from this Mac.
  var isWithdrawn: Bool {
    state.withLock { $0.withdrawn }
  }

  /// Withdraws it for the rest of the session: nothing more is posted, whatever Accessibility says.
  func withdraw() {
    state.withLock { $0.withdrawn = true }
  }
}
