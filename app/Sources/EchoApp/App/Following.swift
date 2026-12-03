import Observation

/// A `follow` in progress, until stopped: a window that closes stops following, so it rebuilds nothing unseen.
@MainActor
final class Following {
  private(set) var isOn = true

  /// Stops it: no more calls to its `apply`.
  func stop() {
    isOn = false
  }
}
