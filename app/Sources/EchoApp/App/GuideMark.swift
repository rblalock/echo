import Foundation

/// Where the permission guide was, kept across launches: Screen Recording's guide ends with macOS's Quit & Reopen,
/// and the copy that opens picks the guide up from here.
struct GuideMark: Codable, Equatable {
  /// Where the guide was opened from, which comes back in front when it is done.
  enum Origin: String, Codable {
    case setup
    case settings

    /// The permissions this place shows, which the guide counts: Setup shows Screen Recording only while this Mac is
    /// shared; Settings shows both.
    ///
    /// - Parameter sharing: Whether this Mac is shared.
    /// - Returns: The permissions.
    func needs(sharing: Bool) -> Set<Permission> {
      switch self {
      case .setup: Set(Permission.needed(sharing: sharing))
      case .settings: Set(Permission.allCases)
      }
    }
  }

  /// How long a mark is picked up after it was written: 10 minutes covers a password and a slow quit, and a launch
  /// later than that never brings back a guide the person left.
  static let resumeWindow = Duration.seconds(600)

  /// The permission guided.
  var permission: Permission
  /// Where the guide was opened from.
  var origin: Origin
  /// Whether a drag of Echo landed in System Settings.
  var dropped: Bool
  /// When it was written.
  var at: Date

  /// Whether a launch at `now` picks the guide up: within ``resumeWindow`` of the mark, and never from a mark the
  /// clock has since gone back past.
  ///
  /// - Parameter now: The launch.
  /// - Returns: Whether to pick it up.
  func resumes(now: Date) -> Bool {
    let age = now.timeIntervalSince(at)
    return age >= 0 && Duration.seconds(age) < Self.resumeWindow
  }
}
