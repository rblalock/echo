import Foundation

/// The time, and waits on it, for the updater. The tests hand in their own.
struct UpdateClock {
  /// The time now, for the once-a-day check.
  let now: () -> Date
  /// Waits for a while, or throws once cancelled.
  let pause: (Duration) async throws -> Void

  /// The wall clock.
  static var live: Self {
    Self(now: { .now }, pause: { try await Task.sleep(for: $0) })
  }
}
