import EchoUI
import Foundation

/// How much of the ghost's demonstration is left for one shape of the guide: ``Motion/ghostLoops`` loops of the time
/// it was seen (hidden while the person points at the icon or holds a button down doesn't count), ending only in a
/// loop's unseen rest, never mid-flight.
struct DemonstrationBudget {
  // The time it was seen before it last hid, and since when it shows now.
  private var seen: TimeInterval = 0
  private var shownSince: Date?
  /// Whether it is used up.
  private(set) var isSpent = false

  /// The seen time after which it ends at the next rest: every loop but the last whole, and the last up to its
  /// landing.
  static var limit: TimeInterval {
    Motion.ghostCycle * Double(Motion.ghostLoops - 1) + Motion.ghostLand
  }

  /// The ghost showed at `now`.
  mutating func appear(at now: Date) {
    if shownSince == nil {
      shownSince = now
    }
  }

  /// The ghost hid at `now`.
  mutating func disappear(at now: Date) {
    guard let since = shownSince else {
      return
    }
    seen += now.timeIntervalSince(since)
    shownSince = nil
  }

  /// Whether the ghost may still show at `now`, its loop having begun at `loopStart`: it is spent once its time is
  /// up and the loop has landed.
  ///
  /// - Parameters:
  ///   - now: When.
  ///   - loopStart: When its loop began.
  /// - Returns: Whether it may show.
  mutating func allows(at now: Date, loopStart: Date) -> Bool {
    guard !isSpent else {
      return false
    }
    let total = seen + (shownSince.map { now.timeIntervalSince($0) } ?? 0)
    let moment = now.timeIntervalSince(loopStart)
      .truncatingRemainder(dividingBy: Motion.ghostCycle)
    if total >= Self.limit && moment >= Motion.ghostLand {
      isSpent = true
    }
    return !isSpent
  }
}
