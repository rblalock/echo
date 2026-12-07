import Foundation

/// When opening the window checks for updates by itself.
nonisolated enum UpdateSchedule {
  /// How often: once a day is plenty for an app that changes every few weeks, and keeps the feed's small file the only
  /// thing Echo fetches unasked.
  static let checkEvery = Duration.seconds(86_400)

  /// Whether a check is due: a day after the last, or at once if the clock went back past it.
  ///
  /// - Parameters:
  ///   - last: When the last check was, if ever.
  ///   - now: The time now.
  /// - Returns: Whether to check.
  static func isDue(after last: Date?, at now: Date) -> Bool {
    guard let last else { return true }
    return now < last || .seconds(now.timeIntervalSince(last)) >= checkEvery
  }
}
