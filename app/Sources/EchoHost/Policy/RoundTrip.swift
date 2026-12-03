/// The link's round trip with no queue in it, from the clock probes this Mac sends: the least of the last ten
/// seconds, so jitter never counts, and followed within a second when the path itself becomes slower (direct to
/// relayed), which the least of four probes in a row, coming back over half a second or more, then shows. Probes held
/// up by a stall come back together, so a stall never passes for a slower path; the queue the pacer allows stays well
/// below the threshold.
struct RoundTrip {
  // How long the least is kept, so a path that moves to a faster route is followed.
  private static let memory: UInt64 = 10_000_000_000
  // Probes go four times a second, so four in a row are a second of them.
  private static let recentCount = 4
  // Four probes in a row this much slower than the least: the path is slower now, not one probe unlucky.
  private static let slower: UInt64 = 40_000_000
  // Four probes sent a quarter second apart come back over about this long; a stall's come back together.
  private static let spread: UInt64 = 500_000_000

  private var least: (ns: UInt64, at: UInt64)?
  // The least since `least` was last set, which takes its place when it expires: of many probes, not only the last
  // four, so jitter doesn't raise it.
  private var leastMeanwhile: UInt64?
  private var recent: [(ns: UInt64, at: UInt64)] = []

  /// The round trip with no queue, once one has been measured.
  var base: UInt64? {
    least?.ns
  }

  /// A probe came back.
  ///
  /// - Parameters:
  ///   - ns: Its round trip, without the time the other Mac held it.
  ///   - at: When it came back, in host time.
  mutating func heard(_ ns: UInt64, at: UInt64) {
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
