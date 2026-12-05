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
