import Foundation

/// What this Mac keeps awake while it shows another: itself for the whole session, so the session lasts while the
/// window is hidden, and its display only while the picture can be seen, as a person watching may not touch it.
struct Wakefulness: Equatable {
  /// The activity options to hold now.
  private(set) var options: ProcessInfo.ActivityOptions

  /// Starts with the picture seen or not.
  ///
  /// - Parameter pictureVisible: Whether the picture can be seen.
  init(pictureVisible: Bool) {
    options = Self.options(pictureVisible: pictureVisible)
  }

  /// The picture can now be seen, or no longer.
  ///
  /// - Parameter visible: Whether it can be seen.
  /// - Returns: The options to hold from now, or nil when they are those already held.
  mutating func picture(visible: Bool) -> ProcessInfo.ActivityOptions? {
    let next = Self.options(pictureVisible: visible)
    guard next != options else {
      return nil
    }
    options = next
    return next
  }

  private static func options(pictureVisible: Bool) -> ProcessInfo.ActivityOptions {
    pictureVisible ? [.idleSystemSleepDisabled, .idleDisplaySleepDisabled] : .idleSystemSleepDisabled
  }
}
