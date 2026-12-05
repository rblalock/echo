/// The link's round trip with no queue in it, from the clock probes this Mac sends: the least of the last ten
/// seconds, so jitter never counts, and followed within a second when the path itself becomes slower (direct to
/// relayed), which the least of four probes in a row, coming back over half a second or more, then shows. Probes held
/// up by a stall come back together, so a stall never passes for a slower path; the queue the pacer allows stays well
/// below the threshold.
struct RoundTrip {
  // How long the least is kept, so a path that moves to a faster route is followed.
  private static let memory: UInt64 = 10_000_000_000
  // The picture hears four probes a second (`ProbeBeat`), so four in a row are a second of them.
  private static let recentCount = 4
  // Four probes in a row this much slower than the least: the path is slower now, not one probe unlucky.
  private static let slower: UInt64 = 40_000_000
  // Four probes sent a quarter second apart come back over about this long; a stall's come back together.
  private static let spread: UInt64 = 500_000_000

  // The last few seconds of round trips, for how much the path's own delay swings.
  private static let historyCount = 20
  private var history: [UInt64] = []
  private var least: (ns: UInt64, at: UInt64)?
  // The least since `least` was last set, which takes its place when it expires: of many probes, not only the last
  // four, so jitter doesn't raise it.
  private var leastMeanwhile: UInt64?
  private var recent: [(ns: UInt64, at: UInt64)] = []

  /// How much the path's round trip swings by itself, as Wi-Fi does: the fifth of the way down from the top of the
  /// last few seconds of probes, over their least. A delay within this is the path, not a queue.
  var jitter: UInt64 {
    guard history.count >= Self.historyCount / 4, let least = history.min() else {
      return 0
    }
    let sorted = history.sorted()
    return sorted[(sorted.count - 1) * 4 / 5] - least
  }

  /// The round trip with no queue, once one has been measured.
  var base: UInt64? {
    least?.ns
  }

  /// The round trip a probe usually takes, the least of the last few seconds with the path's swing: the fifth of the
  /// way down from the top of them, once there are enough, else the least. On a radio that holds traffic,
  /// acknowledgements take this long, not the least. Not `base` and the swing: `base` follows four slow probes in a
  /// row, which a radio's holds make, and the swing would count them twice.
  var usual: UInt64? {
    guard history.count >= Self.historyCount / 4, let least = history.min() else {
      return base
    }
    return least + jitter
  }

  /// A probe came back.
  ///
  /// - Parameters:
  ///   - ns: Its round trip, without the time the other Mac held it.
  ///   - at: When it came back, in host time.
  mutating func heard(_ ns: UInt64, at: UInt64) {
    history.append(ns)
    if history.count > Self.historyCount {
      history.removeFirst()
    }
    recent.append((ns, at))
    if recent.count > Self.recentCount {
      recent.removeFirst()
    }
    let floor =
      recent.map(\.ns)
      .min() ?? ns
    let spread = at - (recent.first?.at ?? at)
    guard let least, ns > least.ns else {
      self.least = (ns, at)
      leastMeanwhile = nil
      return
    }
    leastMeanwhile = min(leastMeanwhile ?? ns, ns)
    if at > least.at + Self.memory {
      self.least = (leastMeanwhile ?? ns, at)
      leastMeanwhile = nil
    } else if recent.count == Self.recentCount, spread >= Self.spread, floor > least.ns + Self.slower {
      self.least = (floor, at)
      leastMeanwhile = nil
    }
  }
}
