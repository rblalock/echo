/// The frames shown lately, and what they add up to: rates over the last second, times over the last five.
struct Stats {
  private static let second: UInt64 = 1_000_000_000
  // Percentiles over five seconds, as the targets are stated; over one second the 95th is just the slowest frame.
  private static let window: UInt64 = 5_000_000_000
  // A frame this long from screen to screen is late: twice the tailnet target's median.
  static let late = Duration.milliseconds(150)

  private var frames: [FrameTiming] = []

  /// Adds a frame that reached the screen, and lets go of those older than five seconds, so the list stays small
  /// whether or not anyone reads it.
  ///
  /// - Parameter timing: Its times.
  mutating func add(_ timing: FrameTiming) {
    let stale = frames.prefix { $0.presentedAt + Self.window < timing.presentedAt }
      .count
    frames.removeFirst(stale)
    frames.append(timing)
  }

  /// How many frames are kept.
  var count: Int {
    frames.count
  }

  /// The summary at `now`; frames older than five seconds are let go.
  ///
  /// - Parameter now: This Mac's host time.
  /// - Returns: The summary, or nil before any frame.
  mutating func summary(at now: UInt64) -> StatsSummary? {
    frames.removeAll { $0.presentedAt + Self.window < now }
    guard let newest = frames.last else {
      return nil
    }
    let lastSecond = frames.filter { $0.presentedAt + Self.second >= now }
    // Sharpening steps show an old picture finer; they say nothing about how fast a new picture arrives.
    let pictures = frames.filter { !$0.sharpening }
    let glass = pictures.map(\.glass)
      .sorted()
    return StatsSummary(
      framesPerSecond: lastSecond.count,
      glass: Self.percentile(glass, 50),
      glassSlowest: Self.percentile(glass, 95),
      late: glass.filter { $0 > Self.late }
        .count,
      encode: Self.median(pictures.map(\.encode)),
      network: Self.median(frames.map(\.network)),
      decode: Self.median(frames.map(\.decode)),
      present: Self.median(frames.map(\.present)),
      bytesPerSecond: lastSecond.reduce(0) { $0 + $1.bytes },
      qp: newest.qp
    )
  }

  private static func median(_ values: [Duration]) -> Duration? {
    percentile(values.sorted(), 50)
  }

  private static func percentile(_ sorted: [Duration], _ percent: Int) -> Duration? {
    guard !sorted.isEmpty else {
      return nil
    }
    return sorted[min(sorted.count - 1, sorted.count * percent / 100)]
  }
}
