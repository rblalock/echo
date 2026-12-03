import Foundation

/// How fast the link to the viewer delivers, learned from how long frames take, and cut when frames start to wait in
/// a queue.
///
/// A frame's trip, from when it left to when its acknowledgement came back, and the path's own round trip, with no
/// queue in it, from the clock probes this Mac sends, are both on this Mac's clock; its one-way delay and arrival gaps
/// cross the two clocks, so only their differences count. What a frame's trip takes beyond the path's round trip is the
/// time its bytes took on the wire, so even one frame alone times the link, as on a fast local network where each
/// frame is acknowledged before the next is made.
struct LinkEstimate {
  // The terminal version measured 0.8 to 3.4 MB/s between two Macs on Wi-Fi; start at the low end and learn upwards.
  static let starting = 800_000
  // A frame the link took only after this long found its queue full: handing one over took 0–3 ms while the link kept
  // up, and 60–310 ms in the seconds its delay spiked, from a Mac on 2.4 GHz Wi-Fi.
  private static let blockedAfter: UInt64 = 20_000_000
  // Never below what a typed letter at 30 Hz needs, never above a fast wired LAN.
  static let rates = 200_000...200_000_000
  // Two frames back to back time the link only when this large: smaller ones take too little time on the wire.
  private static let measurable = 16_000
  // A frame alone from this size that crossed in under `shortestGap` proves the link at least that fast; smaller than
  // `measurable`, it never lowers it, as its time is mostly jitter. A scroll the encoder predicts from the last picture
  // costs 1–5 KB a frame (from a Mac on 2.4 GHz Wi-Fi, at 1728×1116), so with only large frames timed, the rate would
  // never be learned, and only ever cut.
  private static let timeable = 2_000
  // A quick frame may only have been lucky, as on a path that swings, so it raises the rate at most this many times
  // over. Replayed: 2 left a fast local network blurry for a second after connecting; no limit let one lucky frame
  // on a 20 ms-jitter link build a queue a second long; 8 does neither.
  private static let quickRaise = 8
  // Times shorter than this are too short to divide by.
  private static let shortestGap: UInt64 = 1_000_000
  // Samples from the last two seconds, so a link that slows is followed quickly.
  private static let memory: UInt64 = 2_000_000_000
  // A frame that took this much longer than its bytes and the path need waited in a queue: about twice the jitter of
  // an idle Wi-Fi link (pings to a Mac on 2.4 GHz Wi-Fi at 20 a second: 8 ms minimum, 59 ms average).
  private static let queued: UInt64 = 40_000_000
  // The most the path's swing may raise that, as probes wait in any queue the video builds and would read it as swing:
  // a Mac on 2.4 GHz Wi-Fi swings to 60–240 ms, and without this a fall in its rate built a queue 1.6 s long, uncut.
  private static let mostQueued: UInt64 = 100_000_000
  // A queue is the least of this many frames in a row being late, so one frame held up by jitter never cuts.
  private static let queueRun = 4
  // The least path delay is forgotten after ten seconds, so a path that moves (relayed to direct) is followed.
  private static let pathMemory: UInt64 = 10_000_000_000
  // Late this long in a row is a slower path, not a queue.
  private static let lateFor: UInt64 = 1_000_000_000
  // A queue cuts the rate by a quarter, at most once in this long, roughly a round trip on a bad link.
  private static let cutEvery: UInt64 = 100_000_000
  private static let cut = 0.75
  private static let deliveredOver: UInt64 = 500_000_000
  private static let deliveredAtLeast = 4
  // Frames arriving at most this share of the rate they left at: the link is behind, not keeping up.
  private static let behind = 0.75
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
  // Frames the viewer acknowledged lately, for the rate it receives at: the link's rate while a queue stands.
  private var acknowledged: [(at: UInt64, sentAt: UInt64, bytes: Int)] = []
  // How late counts as a queue now: `queued`, or the path's own swing when that is more.
  private var queuedNow = queued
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
  ///   - jitter: How much the path's round trip swings by itself; lateness within it is never a queue.
  ///   - at: Host time the acknowledgement arrived.
  mutating func add(_ frame: Delivery, base: UInt64?, jitter: UInt64, at: UInt64) {
    // On a path that swings by itself, as Wi-Fi does by tens of milliseconds at a time, only lateness beyond that
    // swing is a queue: otherwise every swing cuts the rate, faster than it can recover, down to the floor.
    queuedNow = min(max(Self.queued, jitter), Self.mostQueued)
    acknowledged.append((at, at &- frame.trip, frame.bytes))
    acknowledged.removeAll { $0.at + Self.deliveredOver < at }
    while samples.count > Self.kept, let first = samples.first, first.at + Self.memory < at {
      samples.removeFirst()
    }
    let alone = frame.ahead == 0 ? base : nil
    let gap = frame.bytes >= Self.measurable ? frame.gap : nil
    if frame.bytes >= Self.timeable,
      let sample = Self.sample(bytes: frame.bytes, trip: frame.trip, base: alone, gap: gap)
    {
      if sample.quick || frame.bytes >= Self.measurable {
        samples.append((at, sample.quick ? min(sample.rate, measured * Self.quickRaise) : sample.rate))
      }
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
    // A frame that sets a new quickest path is no queue: the rate goes on recovering, or a rate cut while frames are
    // small, each of which sets it, would never come back.
    guard let over = overQuickest(path, sure: wire <= Self.sure, at: at) else {
      recover(at: at)
      return
    }
    // Only a frame that left behind others can show a queue of ours: one alone that came late met the path's own delay,
    // as a Wi-Fi spike on an idle link, which no cut would help, and cutting there leaves the rate at the floor.
    if recentPaths.count == Self.queueRun, over > Int64(queuedNow), frame.ahead > 0 {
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
    guard over > Int64(queuedNow) else {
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

  /// Whether the link took a frame only after a wait long enough that its own queue was full.
  ///
  /// - Parameter waited: How long handing the frame over took, in nanoseconds.
  /// - Returns: Whether the link's queue was full.
  static func isBlocked(waited: UInt64) -> Bool {
    waited >= blockedAfter
  }

  /// The link took a frame only after a wait: bytes go in faster than they leave, and its own queue is full. Cut by a
  /// quarter at once, without waiting for the frames behind it to come back late. Only by a quarter: a wait says the
  /// rate is too high, not what the link gives, and what was delivered meanwhile is the stall's, near nothing (a
  /// 0.5 s wait cut a Mac on 2.4 GHz Wi-Fi from 3 MB/s to 250 KB/s, and the picture went blurry for six seconds).
  ///
  /// - Parameter at: When, in host time.
  mutating func blocked(at: UInt64) {
    queue(at: at, toDelivered: false)
  }

  // A queue cuts by a quarter, or straight to what the viewer is receiving when the link is behind: frames arriving
  // slower than they left show the link's real rate, so a link whose rate fell, as Wi-Fi's does, is followed at once
  // rather than over a second of cuts that let a queue seconds long build. A link that keeps up delivers only what was
  // sent, which says nothing of what it could carry, so then the cut is a quarter.
  private mutating func queue(at: UInt64, toDelivered: Bool = true) {
    guard at >= lastChange + Self.cutEvery else {
      return
    }
    lastChange = at
    let cut = Double(bytesPerSecond) * Self.cut
    let delivered = toDelivered ? delivered(at: at) : nil
    // Never below the floor, so recovery starts from what the link is believed to give at least.
    cap = max(Double(Self.rates.lowerBound), min(cut, delivered ?? cut))
  }

  // Bytes a second the viewer acknowledged over the last half second, when the link is behind: they arrived at most
  // `behind` of the rate they left at. Nil when it keeps up, or there are too few to say.
  private func delivered(at: UInt64) -> Double? {
    let recent = acknowledged.filter { $0.at + Self.deliveredOver >= at }
    guard recent.count >= Self.deliveredAtLeast, let first = recent.first, let last = recent.last, last.at > first.at,
      last.sentAt > first.sentAt
    else {
      return nil
    }
    let bytes = Double(
      recent.dropFirst()
        .reduce(0) { $0 + $1.bytes }
    )
    let arriving = bytes * 1_000_000_000 / Double(last.at - first.at)
    let leaving = bytes * 1_000_000_000 / Double(last.sentAt - first.sentAt)
    return arriving <= leaving * Self.behind ? arriving : nil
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
