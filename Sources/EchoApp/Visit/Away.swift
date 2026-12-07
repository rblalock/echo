/// Why this Mac can't be at the viewer now: its screen locked, it asleep, or another user's session in front. Each
/// reason ends only with its own way back, so waking while the screen is still locked stays away.
nonisolated struct Away: Equatable {
  /// One reason.
  enum Reason: Hashable {
    /// The screen is locked.
    case locked
    /// This Mac is asleep.
    case asleep
    /// Another user's session is in front.
    case otherUser
  }

  private var reasons: Set<Reason> = []

  /// Whether any reason holds.
  var isAway: Bool {
    !reasons.isEmpty
  }

  /// How this Mac stands as watching begins, before any notice: away while its screen is locked or another account is
  /// in front. Asleep isn't asked, as nothing runs then.
  ///
  /// - Parameters:
  ///   - locked: Whether its screen is locked.
  ///   - onConsole: Whether this account is the one in front.
  /// - Returns: How it stands.
  static func at(locked: Bool, onConsole: Bool) -> Self {
    var now = Self()
    now.note(.locked, holds: locked)
    now.note(.otherUser, holds: !onConsole)
    return now
  }

  /// Notes a reason starting or ending.
  ///
  /// - Parameters:
  ///   - reason: The reason.
  ///   - holds: Whether it started, or ended.
  mutating func note(_ reason: Reason, holds: Bool) {
    if holds {
      reasons.insert(reason)
    } else {
      reasons.remove(reason)
    }
  }
}
