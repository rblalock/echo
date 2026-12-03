import Synchronization

/// The windows of this app that the shared Mac's picture leaves out: those showing another Mac's screen, so a viewer
/// never sees a third Mac through this one, and the picture never shows itself. Echo's other windows, the banner and
/// the prompt, are in the picture, so the viewer sees why its clicks there don't land.
public final class HiddenWindows: Sendable {
  private struct State {
    var numbers: Set<UInt32> = []
    var watchers: [UInt64: @Sendable () -> Void] = [:]
    var next: UInt64 = 0
  }

  private let state = Mutex(State())

  /// Creates an empty set.
  public init() {}

  /// Leaves a window out of the picture from now on.
  ///
  /// - Parameter number: Its window number.
  public func hide(_ number: Int) {
    change { $0.insert(UInt32(truncatingIfNeeded: number)).inserted }
  }

  /// Stops leaving a window out, as it closes.
  ///
  /// - Parameter number: Its window number.
  public func unhide(_ number: Int) {
    change { $0.remove(UInt32(truncatingIfNeeded: number)) != nil }
  }

  /// The windows left out now.
  var numbers: Set<UInt32> {
    state.withLock { $0.numbers }
  }

  /// Calls `changed` whenever the set changes, until ``unwatch(_:)``.
  ///
  /// - Parameter changed: Called on no particular thread.
  /// - Returns: What ``unwatch(_:)`` takes.
  func watch(_ changed: @escaping @Sendable () -> Void) -> UInt64 {
    state.withLock { state in
      state.next += 1
      state.watchers[state.next] = changed
      return state.next
    }
  }

  /// Stops calling a watcher.
  ///
  /// - Parameter token: What ``watch(_:)`` returned.
  func unwatch(_ token: UInt64) {
    _ = state.withLock { $0.watchers.removeValue(forKey: token) }
  }

  // Watchers hear of a real change only: a window shown again, already left out, costs the picture nothing.
  private func change(_ apply: (inout Set<UInt32>) -> Bool) {
    let watchers = state.withLock { state in
      apply(&state.numbers) ? Array(state.watchers.values) : []
    }
    for changed in watchers {
      changed()
    }
  }
}
