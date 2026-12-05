import EchoLink

/// How frames left for the viewer over the last second, for the log: how long each waited between being encoded and
/// being handed to the link, how long the handing took, and how they clumped as they left. Set beside the clumps the
/// viewer logs as frames arrive, it tells clumps made on this Mac from clumps made on the way.
struct DepartureTally {
  private static let every: UInt64 = 1_000_000_000
  private static let millisecond: UInt64 = 1_000_000

  private var since: UInt64?
  private var frames = 0
  private var longestWait: UInt64 = 0
  private var longestHanding: UInt64 = 0
  private var clumps = Clumps()

  /// A frame was handed to the link.
  ///
  /// - Parameters:
  ///   - encodedAt: When it was encoded, in host time.
  ///   - handing: When handing it over began.
  ///   - handed: When the link took it.
  mutating func left(encodedAt: UInt64, handing: UInt64, handed: UInt64) {
    since = since ?? handing
    frames += 1
    longestWait = max(longestWait, handing > encodedAt ? handing - encodedAt : 0)
    longestHanding = max(longestHanding, handed > handing ? handed - handing : 0)
    clumps.add(at: handing)
  }

  /// The line for the second just ended, once a second has passed since the first frame of it; nil until then. A clump
  /// still leaving counts in the next.
  ///
  /// - Parameter now: Host time.
  /// - Returns: The line, after which the counts start over.
  mutating func line(at now: UInt64) -> String? {
    guard let since, now >= since + Self.every else {
      return nil
    }
    let sizes = clumps.take()
    let wait = longestWait / Self.millisecond
    let handing = longestHanding / Self.millisecond
    let line =
      "\(frames) frames, waited up to \(wait) ms to leave, handing up to \(handing) ms, clumps of 1/2/3/4+: \(sizes)"
    self.since = nil
    frames = 0
    longestWait = 0
    longestHanding = 0
    return line
  }
}
