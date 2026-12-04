import EchoLink
import EchoWire
import Foundation

/// A link side bytes share with a picture, run against ``SidePace`` in host time, a millisecond a step: pieces leave at
/// the pace within what the pace lets sit unread, queue in front of the link behind the picture's bytes, and their
/// credit comes back, in order, a round trip of the path's own after the link carried them; a clock probe every 50 ms,
/// as the viewer sends them, waits behind the queue and behind a radio holding traffic, and is heard a round trip
/// later. Seeded, so a run is the same every time.
struct SideLink {
  /// How a run went, over its measured span.
  struct Run {
    /// The median round trip of the probes sent in the span, in nanoseconds.
    var median: UInt64
    /// Their 95th percentile.
    var p95: UInt64
    /// The side bytes' mean rate over the span, in bytes a second.
    var rate: Int
    /// The side bytes the link carried in each second of the run.
    var carried: [Int]
    /// The median round trip of the probes sent in each second of the run.
    var medians: [UInt64] = []
    /// How often the pace cut the rate.
    var cuts = 0

    /// The seconds from the start until the link carried `bytes` of side bytes; nil if it never did.
    func seconds(toCarry bytes: Int) -> Int? {
      var total = 0
      return carried.firstIndex { second in
        total += second
        return total >= bytes
      }
      .map { $0 + 1 }
    }
  }

  private static let millisecond: UInt64 = 1_000_000
  private static let second: UInt64 = 1_000_000_000
  private static let probeEvery: UInt64 = 50

  /// What the link carries, in bytes a second.
  var bytesPerSecond: Double
  /// What the picture takes of it.
  var picture = 300_000.0
  /// The least round trip, with nothing queued and the radio not holding.
  var least: UInt64 = 7 * Self.millisecond
  /// The mean of a probe's own jitter, in milliseconds.
  var jitter = 25.0
  /// How many exponential stages the jitter is the sum of: 1 for an exponential, more for a jitter that seldom comes
  /// near nothing, as on a path whose every probe crosses a busy network.
  var stages = 1
  /// The share of probes that cross with no jitter at all, as a lucky one now and then does.
  var lucky = 0.0
  /// Whether a radio holds traffic now and then for 60–200 ms, a probe sent meanwhile waiting for the end.
  var holds = true
  /// What the link carries from this many seconds on, as a link that becomes slow.
  var falls: (after: UInt64, bytesPerSecond: Double)?
  /// How much the least round trip rises by from this many seconds on, as a path switched to a relay does.
  var rises: (after: UInt64, by: UInt64)?
  /// When set, the least round trip itself wanders within these bounds, to a new value every 2–6 s, as a path over
  /// the internet whose route or far radio changes does.
  var wanders: ClosedRange<UInt64>?
  /// The seconds the viewer is open, its probes going, before side bytes start, as it is before a person drops a
  /// file; a run's times count from when they start.
  var idleFirst: UInt64 = 5
  /// Picks the holds and the jitter.
  var seed: UInt64 = 0

  /// A 2.4 GHz Wi-Fi as one measured on macOS 26.2 swung with nothing else on it (round trip median 55–63 ms, 95th
  /// percentile 177–189 ms, least 7 ms), carrying `bytesPerSecond`.
  static func wifi(_ bytesPerSecond: Double = 1_200_000, seed: UInt64) -> SideLink {
    SideLink(bytesPerSecond: bytesPerSecond, seed: seed)
  }

  /// A path over the internet to a Mac on a busy Wi-Fi, as one measured on macOS 26.2 swung (ping's least 48 ms, mean
  /// 91 ms, most 142 ms, and a probe now and then at 19 ms): its least wanders between 20 and 50 ms every few seconds,
  /// every probe crosses with a jitter that seldom comes near nothing (median 80–92 ms, 95th percentile 137–151 ms),
  /// one in fifty is lucky, and no radio holds. It carries `bytesPerSecond` beside a still picture.
  static func internet(_ bytesPerSecond: Double = 1_000_000, seed: UInt64) -> SideLink {
    var link = SideLink(bytesPerSecond: bytesPerSecond, picture: 30_000, jitter: 55, holds: false, seed: seed)
    link.stages = 4
    link.lucky = 0.02
    link.wanders = 20 * Self.millisecond...50 * Self.millisecond
    return link
  }

  /// A path that holds steady: no radio, and `jitter` milliseconds of jitter on average.
  static func steady(_ bytesPerSecond: Double, least: UInt64, jitter: Double, seed: UInt64 = 0) -> SideLink {
    SideLink(bytesPerSecond: bytesPerSecond, least: least, jitter: jitter, holds: false, seed: seed)
  }

  /// Runs `seconds`, sending side bytes throughout when `sending`, and measures from `from` seconds on.
  func run(sending: Bool, seconds: UInt64 = 30, from: UInt64 = 0) -> Run {
    var random = SplitMix(state: seed)
    var pace = SidePace()
    var holdUntil: UInt64 = 0
    var least = self.least
    var nextWander: UInt64 = 0
    // Bytes in front of the link, oldest first, side ones and the picture's apart.
    var queue: [(side: Double, picture: Double)] = []
    var head = 0
    var queued = 0.0
    var unread = 0
    var written = 0.0
    var credits: [(at: UInt64, bytes: Int)] = []
    var nextPiece: UInt64 = 0
    var probes: [(heard: UInt64, trip: UInt64)] = []
    var trips: [UInt64] = []
    var everySecond = Array(repeating: [UInt64](), count: Int(seconds))
    var carried = Array(repeating: 0.0, count: Int(seconds))
    let picture = self.picture * Double(Self.millisecond) / Double(Self.second)
    let lead = idleFirst * Self.second
    for at in stride(from: UInt64(0), to: lead + seconds * Self.second, by: Int(Self.millisecond)) {
      let started = at >= lead
      let since = at - min(at, lead)
      let fallen = falls.flatMap { started && since >= $0.after * Self.second ? $0.bytesPerSecond : nil }
      let rate = fallen ?? bytesPerSecond
      let risen = rises.flatMap { started && since >= $0.after * Self.second ? $0.by : nil } ?? 0
      if let wanders, at >= nextWander {
        let width = Double(wanders.upperBound - wanders.lowerBound)
        least = wanders.lowerBound + UInt64(width * random.unit())
        nextWander = at + UInt64(2_000 + 4_000 * random.unit()) * Self.millisecond
      }
      if holds, at >= holdUntil, random.unit() < 0.01 {
        holdUntil = at + UInt64(60 + 140 * random.unit()) * Self.millisecond
      }
      while let credit = credits.first, credit.at <= at {
        unread -= credit.bytes
        credits.removeFirst()
      }
      var sent = 0.0
      while sending, started, nextPiece <= at, unread + pace.piece <= pace.unread {
        let piece = pace.piece
        unread += piece
        pace.sent(piece)
        sent += Double(piece)
        nextPiece = max(nextPiece, at - min(at, Self.millisecond)) + pace.gap(after: piece)
      }
      queue.append((sent, picture))
      queued += sent + picture
      var room = rate * Double(Self.millisecond) / Double(Self.second)
      while room > 0, head < queue.count {
        let front = queue[head]
        let total = front.side + front.picture
        let taken = min(room, total)
        let side = total > 0 ? front.side * taken / total : 0
        written += side
        if started {
          carried[Int(since / Self.second)] += side
        }
        queued -= taken
        room -= taken
        if taken < total {
          queue[head] = (front.side - side, front.picture - (taken - side))
        } else {
          head += 1
        }
      }
      while written >= Double(SideCredit.topUp) {
        written -= Double(SideCredit.topUp)
        let back = at + least + risen + (holdUntil > at ? holdUntil - at : 0) + wait(&random)
        credits.append((max(back, credits.last?.at ?? 0), SideCredit.topUp))
      }
      if at / Self.millisecond % Self.probeEvery == 0 {
        let trip =
          least + risen + (holdUntil > at ? holdUntil - at : 0) + wait(&random)
          + UInt64(max(0, queued) / rate * Double(Self.second))
        let heard = at + trip
        probes.insert((heard, trip), at: probes.firstIndex { $0.heard > heard } ?? probes.endIndex)
        if started {
          everySecond[Int(since / Self.second)].append(trip)
        }
        if started, since >= from * Self.second {
          trips.append(trip)
        }
      }
      while let probe = probes.first, probe.heard <= at {
        pace.heard(probe.trip, at: probe.heard)
        probes.removeFirst()
      }
    }
    let sorted = trips.sorted()
    return Run(
      median: sorted[sorted.count / 2],
      p95: sorted[sorted.count * 95 / 100],
      rate: Int(carried[Int(from)...].reduce(0, +) / Double(seconds - from)),
      carried: carried.map { Int($0) },
      medians: everySecond.map { $0.sorted()[$0.count / 2] },
      cuts: pace.cuts
    )
  }

  // A crossing's own jitter: a sum of `stages` exponentials, or none for a lucky one.
  private func wait(_ random: inout SplitMix) -> UInt64 {
    var wait = 0.0
    for _ in 0..<stages {
      wait -= log(1 - random.unit()) * jitter / Double(stages)
    }
    guard lucky == 0 || random.unit() >= lucky else {
      return 0
    }
    return UInt64(wait * Double(Self.millisecond))
  }

  /// A seeded generator, so a modelled link is the same on every run.
  private struct SplitMix {
    var state: UInt64

    mutating func next() -> UInt64 {
      state &+= 0x9E37_79B9_7F4A_7C15
      var mixed = state
      mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
      mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
      return mixed ^ (mixed >> 31)
    }

    // Uniform in [0, 1).
    mutating func unit() -> Double {
      Double(next() >> 11) / Double(1 << 53)
    }
  }
}
