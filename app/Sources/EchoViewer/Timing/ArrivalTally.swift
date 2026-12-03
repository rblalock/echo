import Synchronization

/// How frames arrived over the last second, for the log: how many, how they clumped (each within a few milliseconds of
/// the one before, as Wi-Fi delivers them), and how many were decoded but not drawn as newer ones waited behind. What
/// the screen showed is in the stats, so the frames the drawing left out are the rest. A class, as its `Mutex` can't be
/// copied.
final class ArrivalTally: Sendable {
  private struct Counts {
    var arrived = 0
    var skipped = 0
    // Clumps that ended, by size: one alone, two, three, four or more.
    var clumps = [Int](repeating: 0, count: ArrivalTally.largest)
    var run = 0
    var last: UInt64?
  }

  // Frames closer than this came together: a frame is never encoded sooner than a 60 Hz capture after the last.
  private static let together: UInt64 = 4_000_000
  private static let largest = 4

  private let counts = Mutex(Counts())

  /// A frame arrived.
  ///
  /// - Parameter now: Host time.
  func arrived(at now: UInt64) {
    counts.withLock { counts in
      counts.arrived += 1
      if let last = counts.last, now - last >= Self.together {
        Self.close(&counts)
      }
      counts.run += 1
      counts.last = now
    }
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
        counts.clumps = [Int](repeating: 0, count: Self.largest)
      }
      guard counts.arrived > 0 else {
        return nil
      }
      let sizes = counts.clumps.map(String.init)
        .joined(separator: "/")
      return "\(counts.arrived) arrived, clumps of 1/2/3/4+: \(sizes), \(counts.skipped) skipped"
    }
  }

  private static func close(_ counts: inout Counts) {
    guard counts.run > 0 else {
      return
    }
    counts.clumps[min(counts.run, largest) - 1] += 1
    counts.run = 0
  }
}
