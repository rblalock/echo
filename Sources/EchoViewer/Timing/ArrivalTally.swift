import EchoLink
import Synchronization

/// How frames arrived over the last second, for the log: how many, how they clumped (each within a few milliseconds of
/// the one before, as Wi-Fi delivers them), and how many were decoded but not drawn as newer ones waited behind. What
/// the screen showed is in the stats, so the frames the drawing left out are the rest. A class, as its `Mutex` can't be
/// copied.
final class ArrivalTally: Sendable {
  private struct Counts {
    var arrived = 0
    var total = 0
    var skipped = 0
    var clumps = Clumps()
  }

  private let counts = Mutex(Counts())

  /// A frame arrived.
  ///
  /// - Parameter now: Host time.
  func arrived(at now: UInt64) {
    counts.withLock { counts in
      counts.arrived += 1
      counts.total += 1
      counts.clumps.add(at: now)
    }
  }

  /// Every frame that arrived since the tally began.
  var total: Int {
    counts.withLock { $0.total }
  }

  /// A frame was decoded but not drawn, as newer ones waited.
  func skipped() {
    counts.withLock { $0.skipped += 1 }
  }

  /// What arrived since this was last asked, and starts counting again; a clump still arriving counts next time.
  ///
  /// - Returns: The log line, or nil when nothing arrived.
  func line() -> String? {
    counts.withLock { counts in
      defer {
        counts.arrived = 0
        counts.skipped = 0
      }
      guard counts.arrived > 0 else {
        return nil
      }
      let sizes = counts.clumps.take()
      return "\(counts.arrived) arrived, clumps of 1/2/3/4+: \(sizes), \(counts.skipped) skipped"
    }
  }
}
