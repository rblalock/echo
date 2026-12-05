import Synchronization

/// Whether a session's input is posted now: set once a second by the session's Accessibility check, read for every
/// event without asking macOS again, shut until the session it replaced has let go of everything, and withdrawn for
/// good when the session is ended from this Mac. It also follows the lock, for files dropped. A class, as its `Mutex`
/// can't be copied.
final class InputGate: Sendable {
  private let state: Mutex<(allowed: Bool, withdrawn: Bool, locked: Bool, waiting: Bool, stops: Int)>

  /// Creates the gate.
  ///
  /// - Parameters:
  ///   - allowed: Whether input is posted to begin with.
  ///   - waiting: Whether it stays shut until ``open()``, as while the session replaced lets go.
  init(_ allowed: Bool, waiting: Bool = false) {
    state = Mutex((allowed, false, false, waiting, 0))
  }

  /// How many times input stopped being taken, by losing control, the lock or the end from here: a press noted before
  /// the last stop is no longer the viewer's.
  var stops: Int {
    state.withLock { $0.stops }
  }

  /// The session replaced has let go of everything: input may be posted from now.
  func open() {
    state.withLock { $0.waiting = false }
  }

  /// Whether the screen is locked.
  var isLocked: Bool {
    state.withLock { $0.locked }
  }

  /// The screen locked or unlocked.
  ///
  /// - Parameter locked: Whether it is locked.
  func lock(_ locked: Bool) {
    state.withLock { state in
      state.stops += locked && !state.locked ? 1 : 0
      state.locked = locked
    }
  }

  /// Whether input is posted.
  var isAllowed: Bool {
    state.withLock { $0.allowed && !$0.withdrawn && !$0.waiting }
  }

  /// Changes it; once withdrawn, input stays shut whatever is set.
  ///
  /// - Parameter allowed: Whether input is posted.
  func set(_ allowed: Bool) {
    state.withLock { state in
      state.stops += !allowed && state.allowed ? 1 : 0
      state.allowed = allowed
    }
  }

  /// Whether the session was ended from this Mac.
  var isWithdrawn: Bool {
    state.withLock { $0.withdrawn }
  }

  /// Withdraws it for the rest of the session: nothing more is posted, whatever Accessibility says.
  func withdraw() {
    state.withLock { state in
      state.stops += state.withdrawn ? 0 : 1
      state.withdrawn = true
    }
  }
}
