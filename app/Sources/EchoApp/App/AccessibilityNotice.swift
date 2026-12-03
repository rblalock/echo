/// How long Accessibility can take to read as changed after macOS's notice says it changed: read it again this often,
/// this many times.
enum AccessibilityNotice {
  /// The wait between reads.
  static let every = Duration.milliseconds(250)
  /// How many reads at most.
  static let tries = 8
}
