import Foundation

/// How fast the link to the viewer delivers, learned from how long frames take, and cut when frames start to wait in
/// a queue.
///
/// A frame's trip, from when it left to when its acknowledgement came back, and the path's own round trip, with no queue
/// in it, from the clock probes this Mac sends, are both on this Mac's clock; its one-way delay and arrival gaps cross
/// the two clocks, so only their differences count. What a frame takes beyond
/// that is the time its bytes took on the wire, so even one frame alone times the link, as on a fast local network
/// where each frame is acknowledged before the next is made.
struct LinkEstimate {
  // The terminal version measured 0.8 to 3.4 MB/s from isswork to issBook; start at the low end and learn upwards.
  static let starting = 800_000
  // Never below what a typed letter at 30 Hz needs, never above a fast wired LAN.
  static let rates = 200_000...200_000_000
  // Only frames this large take long enough on the wire to time the link by.
  private static let measurable = 16_000
  // Times shorter than this are too short to divide by.
  private static let shortestGap: UInt64 = 1_000_000
  // Samples from the last two seconds, so a link that slows is followed quickly.
  private static let memory: UInt64 = 2_000_000_000
  // A frame that took this much longer than its bytes and the path need waited in a queue: about twice the jitter of
  // an idle Wi-Fi link (ping to isswork at 20 a second: 8 ms minimum, 59 ms average).
  private static let queued: UInt64 = 40_000_000
  // A queue is the least of this many frames in a row being late, so one frame held up by jitter never cuts.
  private static let queueRun = 4
  // The least path delay is forgotten after ten seconds, so a path that moves (relayed to direct) is followed.
  private static let pathMemory: UInt64 = 10_000_000_000
  // Late this long in a row is a slower path, not a queue.
  private static let lateFor: UInt64 = 1_000_000_000
  // A queue cuts the rate by a quarter, at most once in this long, roughly a round trip on a bad link.
  private static let cutEvery: UInt64 = 100_000_000
  private static let cut = 0.75
  // A cut rate recovers by this much each `cutEvery` without a queue, so a cut is undone within about a second.
  private static let recovery = 1.05

  // The rate is read from at least this many recent samples, however old: two seconds of typing, which times nothing,
  // would otherwise leave one squeezed arrival to set it alone.
  private static let kept = 8
  // Only a frame whose bytes took at most this long on the wire, at the rate believed, may set the quickest path delay:
  // for a longer one, a rate believed too low would make its path look shorter than it is, and every frame after it
  // late, as on a long link after a cut.
  private static let sure: UInt64 = 10_000_000

  private var samples: [(at: UInt64, bytesPerSecond: Int)] = []
  private var measured = starting
  private var cap: Double?
  private var lastChange: UInt64 = 0
  // The last few frames' one-way path delays: their delay less the time their bytes and those ahead took.
  private var recentPaths: [UInt64] = []
  private var quickest: (delay: UInt64, at: UInt64)?
  private var lateSince: UInt64?

  /// The delivery rate in bytes a second.
  var bytesPerSecond: Int {
    let rate = cap.map { min(Double(measured), $0) } ?? Double(measured)
    return min(max(Int(rate), Self.rates.lowerBound), Self.rates.upperBound)
  }

  /// One frame the viewer received.
  ///
  /// - Parameters:
  ///   - frame: How it got there.
  ///   - base: The path's round trip with no queue, once known.
  ///   - at: Host time the acknowledgement arrived.
  mutating func add(_ frame: Delivery, base: UInt64?, at: UInt64) {
    while samples.count > Self.kept, let first = samples.first, first.at + Self.memory < at {
      samples.removeFirst()
    }
    let alone = frame.ahead == 0 ? base : nil
    if frame.bytes >= Self.measurable,
      let sample = Self.sample(bytes: frame.bytes, trip: frame.trip, base: alone, gap: frame.gap)
    {
      // A frame too quick to time raises the rate by at most double, so the estimate climbs a fast link in a few
      // frames, while one lucky frame on a jittery link, or a round trip read high, can't swing it.
      samples.append((at, sample.quick ? min(sample.rate, measured * 2) : sample.rate))
    }
    let rates = samples.map(\.bytesPerSecond)
      .sorted()
    if !rates.isEmpty {
      // The fifth of the way down from the top: never the single highest of a few.
      measured = rates[(rates.count - 1) * 4 / 5]
    }
    // The frame's one-way delay beyond its own bytes and those ahead of it at the rate believed: what the path and any
    // queue took. Against the least of these, more than `queued` is a queue the pacer didn't allow, or a rate believed
    // too high.
    let wire = UInt64(Double(frame.ahead + frame.bytes) / Double(bytesPerSecond) * 1_000_000_000)
    let path = frame.delay &- wire
    recentPaths.append(path)
    if recentPaths.count > Self.queueRun {
      recentPaths.removeFirst()
    }
    guard let over = overQuickest(path, sure: wire <= Self.sure, at: at) else {
      return
    }
    if recentPaths.count == Self.queueRun, over > Int64(Self.queued) {
      queue(at: at)
    } else {
      recover(at: at)
    }
  }

  // How far the least of the recent path delays is over the quickest one, kept ten seconds; nil when this frame's path
  // became the quickest, which only a frame `sure` of its path may. Delays are compared by their signed difference,
  // which stays right across a wrap. Frames late for over a second in a row aren't a queue the pacer would let last:
  // the path became slower, or the viewer's clock jumped as its Mac slept, and the least of them becomes the quickest.
  private mutating func overQuickest(_ path: UInt64, sure: Bool, at: UInt64) -> Int64? {
    guard let known = quickest else {
      if sure {
        quickest = (path, at)
      }
      lateSince = nil
      return nil
    }
    let under = Int64(bitPattern: path &- known.delay)
    if sure, under <= 0 || known.at + Self.pathMemory < at {
      quickest = (path, at)
      lateSince = nil
      return nil
    }
    if under <= 0 {
      lateSince = nil
      return under
    }
    let least = recentPaths.min { Int64(bitPattern: $0 &- $1) < 0 } ?? path
    let over = Int64(bitPattern: least &- known.delay)
    guard over > Int64(Self.queued) else {
      lateSince = nil
      return over
    }
    guard let since = lateSince else {
      lateSince = at
      return over
    }
    guard at >= since + Self.lateFor else {
      return over
    }
    quickest = (least, at)
    lateSince = nil
    cap = nil
    return nil
  }

  // Two frames back to back time the link by the gap between their arrivals; one that left with nothing ahead of it, by
  // its trip beyond the path's, or at least as fast as a millisecond for its bytes when it was quicker than that.
  private static func sample(bytes: Int, trip: UInt64, base: UInt64?, gap: UInt64?) -> (rate: Int, quick: Bool)? {
    if let gap, gap >= shortestGap {
      return (Int(Double(bytes) * 1_000_000_000 / Double(gap)), false)
    }
    guard let base else {
      return nil
    }
    // A frame that took less than `shortestGap` beyond the round trip is too quick to time, but proves the link
    // carries at least its bytes in that long: as on a fast local network, where coarse frames cross in under a
    // millisecond and would otherwise never let the rate, and the quality, rise.
    let beyond = trip > base ? trip - base : 0
    return (Int(Double(bytes) * 1_000_000_000 / Double(max(beyond, shortestGap))), beyond < shortestGap)
  }

  private mutating func queue(at: UInt64) {
    guard at >= lastChange + Self.cutEvery else {
      return
    }
    lastChange = at
    // Never below the floor, so recovery starts from what the link is believed to give at least.
    cap = max(Double(Self.rates.lowerBound), Double(bytesPerSecond) * Self.cut)
  }

  private mutating func recover(at: UInt64) {
    guard let cap, at >= lastChange + Self.cutEvery else {
      return
    }
    let steps = Double(at - lastChange) / Double(Self.cutEvery)
    let raised = cap * pow(Self.recovery, steps)
    lastChange = at
    self.cap = raised >= Double(measured) ? nil : raised
  }
}
