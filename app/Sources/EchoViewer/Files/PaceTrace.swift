import EchoLink

/// The side pace through one transfer, a second at a time, for its log line: the rate it allowed, what went on the
/// wire, the queue it read against its target over its base, and its cuts, so a slow transfer shows what held it.
struct PaceTrace {
  private static let second: UInt64 = 1_000_000_000

  private var last: UInt64?
  private var wire: UInt64 = 0
  private var cuts: Int
  private var seconds: [String] = []

  /// Starts a trace as a transfer starts.
  ///
  /// - Parameter cuts: The pace's cuts so far.
  init(cuts: Int) {
    self.cuts = cuts
  }

  /// A probe came back: a second's entry once a second has passed since the last.
  ///
  /// - Parameters:
  ///   - pace: The pace as the probe left it.
  ///   - wire: The bytes on the wire so far.
  ///   - at: When, in host time.
  mutating func note(_ pace: SidePace, wire: UInt64, at: UInt64) {
    guard let last else {
      self.last = at
      self.wire = wire
      return
    }
    guard at >= last + Self.second else {
      return
    }
    let went = (wire - min(self.wire, wire)) * Self.second / (at - last) / 1000
    let queue = pace.queue.map { "\($0 / 1_000_000)" } ?? "-"
    let base = pace.base.map { "\($0 / 1_000_000)" } ?? "-"
    seconds.append(
      "\(pace.bytesPerSecond / 1000)/\(went) q\(queue)/\(pace.target / 1_000_000)+\(base) c\(pace.cuts - cuts)"
    )
    self.last = at
    self.wire = wire
    cuts = pace.cuts
  }

  /// Each second as rate/sent KB/s, queue/target+base ms and cuts.
  var line: String {
    seconds.joined(separator: " ")
  }
}
