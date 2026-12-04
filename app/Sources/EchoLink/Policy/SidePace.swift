import EchoWire

/// How fast side bytes may leave this Mac, so the picture and input never wait long behind them: a rate that climbs
/// quickly while the round trip stays at what the path gives, then keeps the queue it adds near a small target, as a
/// low-priority bulk transport does.
///
/// The queue is the least of the last four probes' round trips over a base. A queue adds to every probe alike, while a
/// Wi-Fi's own swings add to most probes but seldom to four in a row, so the least of four keeps the queue and sheds
/// most of the swing. A median keeps the swing: on a 2.4 GHz Wi-Fi (macOS 26.2) the round trip's 1 s median swung
/// 23 ms over its least at its median and 56 ms at its 95th percentile with nothing else on the link, and a rule that
/// halved the rate whenever it passed 30 ms held it near its floor: a 6.3 MB file took 87 s.
///
/// The base is what that same least of four reads while this Mac adds no queue: long after side bytes last left, and
/// in a dip, when the rate drops to its floor for a moment and its own queue drains. It was the least of ten seconds'
/// probes, which on a path over the internet sat 30–40 ms under any four in a row: one lucky probe set it, and every
/// step read a queue past the target. A 35 MB file to a Mac whose round trip swung 48–142 ms went at 214 KB/s, cut 287
/// times in 166 s, while a TCP stream beside it got 880 KB/s.
///
/// The rate grows by a quarter a step until a queue first shows, then by a share that shrinks as the queue nears the
/// target, and falls by a share that grows with how far the queue passed it. Every few seconds of sending it dips, so
/// a queue that stood all along can't become the base, and it dips at once when a queue stays past the target, as one
/// does when the path's own round trip rose.
///
/// Every number here was tuned against modelled links, each with a picture on it, the viewer open five seconds before
/// the drop. On a path swinging as that one did (least 20–50 ms, wandering every few seconds, median 82–92 ms) and
/// carrying 1 MB/s, side bytes went at 680–830 KB/s beside a still picture, against 73–198 KB/s before, the round
/// trip's median 15–39 ms higher; beside a 300 KB/s picture at 570–620 KB/s, against 76–251. On a Wi-Fi with a
/// 1.2 MB/s link and a 300 KB/s picture (median 55–63 ms, 95th percentile 177–189 ms, least 7 ms) at 740–800 KB/s,
/// against 610–740, the median 29–49 ms higher, against 6–16; carrying 6 MB/s at 1.4–1.7 MB/s; on a steady 3 MB/s
/// path at 2.3 MB/s, the median 7 ms higher; and where that Wi-Fi's rate fell tenfold, the queue was gone in 2–3 s.
/// A real link measured with real files corrects them.
public struct SidePace: Sendable {
  // Never so slow a file stops moving, never faster than a fast wired network.
  static let rates = 64_000...200_000_000
  // A first rate a Wi-Fi with a picture on it carries; the quick rise leaves it within a second where there is room.
  static let starting = 250_000
  // A piece is this much of the rate, so one never sits long in front of a frame or a key: 2, 5 and 10 ms held the
  // lanes alike on that Wi-Fi.
  private static let pieceTime: UInt64 = 5_000_000
  // At least a packet, and at most a data message.
  static let leastPiece = 1_200
  // The rate changes at most this often, and only as a probe comes back.
  private static let step: UInt64 = 100_000_000
  // The recent round trip is the least of this many probes, as the viewer sends one every 50 ms: the least of a
  // second's probes followed a queue 250 ms late, and the rate ran past the link meanwhile; the least of six held the
  // modelled Wi-Fi's median 20–40 ms higher for 5% more.
  private static let recent = 4
  // Each second's least is kept for this many seconds: the base never sits more than `ceiling` over the least of them,
  // so a base read behind a queue that hadn't drained can't let side bytes add more than that. A dip whose probes sent
  // just before it read sat no more than `flat`, or the target if more, over its reading had drained; if all its
  // probes sat more than the ceiling and the target over that least, the path's own round trip rose, and the dip's
  // least is the base. Held under the ceiling, a path whose round trip rose 100 ms, as a switch to a relay does, sent
  // at 64 KB/s for 7 s; without the target on top, a 2.4 GHz Wi-Fi's radio holds were taken for a rise, and its
  // median rose 10 ms more.
  private static let span: UInt64 = 1_000_000_000
  private static let floorCount = 10
  private static let ceiling: UInt64 = 40_000_000
  private static let flat: UInt64 = 20_000_000
  // The base is the median of the last this many readings taken while side bytes were idle, one a step, or of the
  // last this many dips: a dip reads only three probes, and on the path over the internet one dip's reading was 30 ms
  // from the next.
  private static let idleReadings = 10
  private static let dipReadings = 3
  // Side bytes are idle once none left for this long, so a queue a transfer left behind has drained.
  private static let idle: UInt64 = 2_000_000_000
  // The queue side bytes may add: half how far a second's median sits over its least, the path's own swing, over the
  // last five seconds, within these bounds. A fixed 20 ms held a clean path's round trip 30 ms higher, the rate
  // overshooting the target while the probes caught up; a 10 ms target on the swinging Wi-Fi cut the rate on its
  // swings alone, to 180–500 KB/s. 40 ms gave the path over the internet 2% more and the Wi-Fi's median 15 ms more.
  private static let targets: ClosedRange<UInt64> = 10_000_000...30_000_000
  private static let spreadCount = 5
  // Until a queue first shows, the rate grows by this share a step.
  private static let quickRise = 0.25
  // After, it grows by up to this share a step, the less the nearer the queue is to the target: 15% made the rate swing
  // past the link and back on the modelled Wi-Fi, to 370–530 KB/s.
  private static let gain = 0.1
  // Past the target it falls by this share for each target's worth over, at most by half a step: a 10% share cut the
  // rate on the Wi-Fi's swings to 500–630 KB/s, and a cap of a fifth left a fallen link's queue standing 3 s.
  private static let cutGain = 0.05
  private static let deepest = 0.5
  // A stream held back by its credit sends what the link carries over this long, which a cut starts from: the rate
  // it was paced at may be far above that.
  private static let carriedSpan: UInt64 = 500_000_000
  // After this long of sending the rate drops to its floor for `dip`, then comes back to where it was: under 4% of the
  // time. The probes sent in its last `settled` read the base.
  private static let dipEvery: UInt64 = 8_000_000_000
  private static let dip: UInt64 = 300_000_000
  private static let settled: UInt64 = 150_000_000
  // A queue past the target this long dips at once, if the last dip ended `earliestDip` ago. A dip is first as long as
  // what this Mac has on its way takes to drain, at most `longestDrain`: behind a link that fell to 600 KB/s, a 300 ms
  // dip read the base behind a quarter of the window still queued, and side bytes then held 60–100 ms more.
  private static let stuck: UInt64 = 500_000_000
  private static let earliestDip: UInt64 = 2_000_000_000
  private static let longestDrain: UInt64 = 2_000_000_000
  // What may be on its way unread is what the rate sends in this long, within the credit window and never so little the
  // receiver's credit can't come back: a link that falls then holds less of it, and a dip drains it. The window alone
  // left a fallen link's queue 400–500 ms deep for a second longer.
  private static let flight: UInt64 = 250_000_000
  // The rate rises only while what was sent kept up with at least this share of it, so a stream waiting for credit or
  // for the disk doesn't climb to a rate it never used.
  private static let used = 0.5

  private var trips: [UInt64] = []
  private var leasts: [UInt64] = []
  private var spreads: [UInt64] = []
  private var spanStart: UInt64?
  private var spanTrips: [UInt64] = []
  private var lastStep: UInt64?
  private var sentSinceStep = 0
  private var sends: [(at: UInt64, bytes: Int)] = []
  private var quick = true
  // When side bytes began to go without a break, or the last dip ended.
  private var sendingSince: UInt64?
  // When side bytes last left.
  private var lastSent: UInt64?
  // The rate to come back to, and when, while a dip lasts.
  private var dipping: (until: UInt64, rate: Int)?
  // The span whose probes read the base in a dip, the least of them so far, the least of those sent in as long a span
  // just before it, and the rate before the queue that led to the dip first showed.
  private var reading: (start: UInt64, from: UInt64, until: UInt64, least: UInt64?, before: UInt64?, rate: Int)?
  // The readings the base is the median of: idle ones, or, once a dip read it, the dips'.
  private var readings: [UInt64] = []
  private var dipsRead: [UInt64] = []
  // What a dip read once the path's own round trip rose.
  private var raised: UInt64?
  // Since when the queue has stayed past the target, and the rate before it first passed it, which dips meanwhile
  // keep.
  private var pastSince: UInt64?
  private var beforeQueue: Int?

  /// The rate side bytes may leave at, in bytes a second.
  public private(set) var bytesPerSecond = Self.starting

  /// How often a queue past the target cut the rate.
  public private(set) var cuts = 0

  /// A pace before any round trip: the starting rate.
  public init() {}

  /// The next piece's size, in bytes: 5 ms of the rate, at least a packet and at most a data message.
  public var piece: Int {
    let bytes = Int(UInt64(bytesPerSecond) * Self.pieceTime / 1_000_000_000)
    return min(max(bytes, Self.leastPiece), FileData.longest)
  }

  /// The most bytes of entries and data that may be sent and not yet given back as credit: 250 ms of the rate, within
  /// the window, and never under a top-up and the largest piece, which the receiver's credit needs to come back.
  public var unread: Int {
    let least = SideCredit.topUp + Framing.headerSize + FileData.longest
    let ofRate = Int(UInt64(bytesPerSecond) * Self.flight / 1_000_000_000)
    return min(max(ofRate, least), FileCredit.window)
  }

  /// How long after a piece leaves the next may follow, at the rate, and never longer than a dip.
  ///
  /// - Parameter bytes: The piece's size.
  /// - Returns: The wait, in nanoseconds.
  public func gap(after bytes: Int) -> UInt64 {
    // A piece sized before a dip and sent during it, as one waiting for credit is, would be charged at the floor:
    // 64 KiB held the stream a second, three times the dip.
    min(UInt64(bytes) * 1_000_000_000 / UInt64(bytesPerSecond), Self.dip)
  }

  /// Side bytes left.
  ///
  /// - Parameter bytes: How many.
  public mutating func sent(_ bytes: Int) {
    sentSinceStep += bytes
  }

  /// A probe came back.
  ///
  /// - Parameters:
  ///   - roundTrip: Its round trip, in nanoseconds, without the time the other Mac held it.
  ///   - at: When it came back, in host time.
  public mutating func heard(_ roundTrip: UInt64, at: UInt64) {
    trips.append(roundTrip)
    trips = Array(trips.suffix(Self.recent))
    if let raised, trips.count == Self.recent, let recent = trips.min(), recent + Self.ceiling < raised {
      self.raised = nil
    }
    read(roundTrip, at: at)
    remember(roundTrip, at: at)
    adjust(at: at)
  }

  /// The least the base may sit `ceiling` over: the least round trip of the last ten seconds, or what a dip read since
  /// the path's own round trip rose; nil before any probe.
  var floor: UInt64? {
    let least = min(leasts.min() ?? .max, spanTrips.min() ?? .max)
    guard least < .max else {
      return nil
    }
    return max(least, raised ?? 0)
  }

  /// What the recent round trip reads while this Mac adds no queue; nil before any probe.
  public var base: UInt64? {
    guard let floor else {
      return nil
    }
    // Before any reading the least of the probes is the base, which errs towards cutting.
    let sorted = readings.sorted()
    guard !sorted.isEmpty else {
      return floor
    }
    return min(sorted[sorted.count / 2], floor + Self.ceiling)
  }

  /// How far the recent round trip is over its base; nil until enough probes came back.
  public var queue: UInt64? {
    guard trips.count == Self.recent, let recent = trips.min() else {
      return nil
    }
    return recent - min(base ?? recent, recent)
  }

  /// The queue side bytes may add, from how far the path swings by itself.
  public var target: UInt64 {
    let sorted = spreads.sorted()
    guard !sorted.isEmpty else {
      return Self.targets.upperBound
    }
    return min(max(sorted[sorted.count / 2] / 2, Self.targets.lowerBound), Self.targets.upperBound)
  }

  // Reads the base from the probes sent in a dip's last moment, once a probe sent after it came back.
  private mutating func read(_ roundTrip: UInt64, at: UInt64) {
    guard var reading else {
      return
    }
    let sentAt = at - min(at, roundTrip)
    if sentAt >= reading.until {
      self.reading = nil
      guard let least = reading.least else {
        return
      }
      dipsRead.append(least)
      dipsRead = Array(dipsRead.suffix(Self.dipReadings))
      readings = dipsRead
      follow(least, before: reading.before, rate: reading.rate)
    } else if sentAt >= reading.from {
      reading.least = min(reading.least ?? roundTrip, roundTrip)
      self.reading = reading
    } else if sentAt >= reading.start {
      reading.before = min(reading.before ?? roundTrip, roundTrip)
      self.reading = reading
    }
  }

  // Takes a dip whose every probe sat past the ceiling and the target, and whose round trip had stopped falling as it
  // read, as the path's own round trip having risen: the dip's least is the base and the least the ceiling counts
  // from, until a recent round trip under it by more than the ceiling, or a later dip's reading under it as far as a
  // reading may swing, says it was a moment's swing; and the rate goes back to where it was before the rise was taken
  // for a queue.
  private mutating func follow(_ least: UInt64, before: UInt64?, rate: Int) {
    let whole = min(least, before ?? least)
    if let raised, whole + max(Self.flat, target) < raised {
      self.raised = nil
    }
    guard let before, before <= least + max(Self.flat, target) else {
      return
    }
    guard let floor, whole > floor, whole - floor > Self.ceiling + target else {
      return
    }
    raised = whole
    dipsRead = [whole]
    readings = dipsRead
    if var dipping {
      dipping.rate = max(dipping.rate, rate)
      self.dipping = dipping
    } else {
      bytesPerSecond = max(bytesPerSecond, rate)
    }
  }

  // Closes each second's span into its least and how far its median sits over that, keeping the last few.
  private mutating func remember(_ roundTrip: UInt64, at: UInt64) {
    let start = spanStart ?? at
    spanStart = start
    spanTrips.append(roundTrip)
    guard at >= start + Self.span else {
      return
    }
    let sorted = spanTrips.sorted()
    leasts.append(sorted[0])
    leasts = Array(leasts.suffix(Self.floorCount))
    spreads.append(sorted[(sorted.count - 1) / 2] - sorted[0])
    spreads = Array(spreads.suffix(Self.spreadCount))
    spanTrips = []
    spanStart = at
  }

  private mutating func adjust(at: UInt64) {
    let last = lastStep ?? at
    guard lastStep == nil || at >= last + Self.step else {
      return
    }
    let elapsed = Double(at - last) / 1_000_000_000
    let sent = sentSinceStep
    let kept = elapsed > 0 && Double(sent) >= Double(bytesPerSecond) * elapsed * Self.used
    sends.append((at, sent))
    sends.removeAll { $0.at + Self.carriedSpan <= at }
    let carried = Double(sends.reduce(0) { $0 + $1.bytes }) * 1_000_000_000 / Double(Self.carriedSpan)
    lastStep = at
    sentSinceStep = 0
    if sent > 0 {
      lastSent = at
    } else if dipping == nil, lastSent.map({ at >= $0 + Self.idle }) ?? true, trips.count == Self.recent,
      let recent = trips.min()
    {
      readings = dipsRead.isEmpty ? readings : []
      dipsRead = []
      readings.append(recent)
      readings = Array(readings.suffix(Self.idleReadings))
    }
    if let dipping {
      guard at >= dipping.until else {
        return
      }
      bytesPerSecond = dipping.rate
      self.dipping = nil
      sendingSince = at
      return
    }
    // Between transfers the rate stays where the last one left it.
    guard carried > 0, let queue else {
      sendingSince = nil
      pastSince = nil
      beforeQueue = nil
      return
    }
    let since = sendingSince ?? at
    sendingSince = since
    // A step nothing left in is waiting for credit, which the next step that sends cuts from, or is past the
    // transfer's end: cutting on the queue a transfer left behind took the rate to a fifth or less after 8 of 16
    // transfers on the modelled Wi-Fi, and the next transfer started there.
    guard sent > 0 else {
      return
    }
    let target = target
    pastSince = queue > target ? pastSince ?? at : nil
    beforeQueue = queue > target ? beforeQueue ?? bytesPerSecond : nil
    let stuck = pastSince.map { at >= $0 + Self.stuck && at >= since + Self.earliestDip } ?? false
    if at >= since + Self.dipEvery && queue <= target || stuck {
      let draining = UInt64(Double(unread) / carried * 1_000_000_000)
      let drain = min(max(queue, draining, Self.dip - Self.settled), Self.longestDrain)
      dipping = (at + drain + Self.settled, bytesPerSecond)
      reading = (at, at + drain, at + drain + Self.settled, nil, nil, beforeQueue ?? bytesPerSecond)
      pastSince = nil
      bytesPerSecond = Self.rates.lowerBound
      return
    }
    let off = (Double(target) - Double(queue)) / Double(target)
    if off < 0 {
      quick = false
      cuts += 1
      // What was carried counts only once the stream has sent for a whole span since it began or a dip ended: the
      // span before holds the time it sat idle or at the floor, and a cut from it went to the floor.
      let whole = at >= since + Self.carriedSpan
      let from = kept || !whole ? Double(bytesPerSecond) : min(Double(bytesPerSecond), carried)
      bytesPerSecond = Self.bounded(from * max(Self.deepest, 1 + Self.cutGain * off))
    } else if kept {
      quick = quick && queue < target / 2
      bytesPerSecond = Self.bounded(Double(bytesPerSecond) * (1 + (quick ? Self.quickRise : Self.gain * off)))
    }
  }

  private static func bounded(_ rate: Double) -> Int {
    min(max(Int(rate), rates.lowerBound), rates.upperBound)
  }
}
