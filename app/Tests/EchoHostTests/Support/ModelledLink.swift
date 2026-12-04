import Foundation

@testable import EchoHost

/// The schedule run against a modelled link, in host time: captures at 60 Hz, an encoder of fixed speed, a link of
/// fixed rate and one-way delay that sends frames in order, acknowledgements and clock probes coming back over the same
/// path, through a radio that holds them when the link is Wi-Fi. Deterministic, so a tuning change that costs frames or
/// delay fails a test instead of being felt.
struct ModelledLink {
  /// How a run went.
  struct Run {
    /// New pictures that left in the measured window, a second's worth each.
    var framesPerSecond: Double
    /// The median time from capture to arrival, in milliseconds.
    var delay: Double
    /// The median time from capture to arrival over the run's last second, in milliseconds: a queue that keeps growing
    /// shows here above ``delay``.
    var lastDelay: Double
    /// The longest time from capture to arrival, in milliseconds.
    var worstDelay: Double
    /// The median quantizer of new pictures.
    var qp: Int
    /// The median rate the schedule sent at as new pictures left, in bytes a second.
    var rate: Int
    /// The median rate the schedule believed delivered as new pictures left, in bytes a second.
    var delivered: Int
    /// The median number of frames already on their way as a new picture left.
    var ahead: Int
    /// From the end of the scroll until a sharpening step at sharp text arrived, in milliseconds; nil if none did.
    var sharpAfter: Double?
  }

  /// A Wi-Fi radio that holds what crosses it and lets it go in clumps, as a Mac on crowded 2.4 GHz Wi-Fi does: its
  /// least round trip a few milliseconds, its usual one 80–110 ms each way, now and then a few hundred.
  struct Radio {
    /// How long the radio holds traffic between two releases, in milliseconds.
    var holds: ClosedRange<UInt64> = 80...110
    /// One hold in about this many is a long one.
    var longEvery: UInt64 = 25
    /// How long a long hold lasts, in milliseconds.
    var longHolds: ClosedRange<UInt64> = 200...500
    /// Picks the holds, so a run is the same every time.
    var seed: UInt64 = 7

    // The moments the radio lets traffic go, up to `end`, a different run of them for each way.
    func releases(to end: UInt64, way: UInt64) -> [UInt64] {
      var state = seed &* 6_364_136_223_846_793_005 &+ way
      func next(_ range: ClosedRange<UInt64>) -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return range.lowerBound + (state >> 33) % (range.upperBound - range.lowerBound + 1)
      }
      var moments: [UInt64] = []
      var at: UInt64 = 0
      while at < end {
        let long = next(1...longEvery) == 1
        at += next(long ? longHolds : holds) * 1_000_000
        moments.append(at)
      }
      return moments
    }
  }

  private enum Event {
    case capture
    case encoded
    case acknowledged(id: UInt32, received: UInt64)
    case probe
    case probed(sent: UInt64, reached: UInt64)
    case wake
  }

  private struct Sent {
    let capturedAt: UInt64
    let arrived: UInt64
    let qp: UInt8
    let sharpening: Bool
    let rate: Int
    let delivered: Int
    let ahead: Int
  }

  private static let millisecond: UInt64 = 1_000_000
  private static let captureEvery: UInt64 = 16_666_667
  private static let probeEvery = 250 * millisecond
  private static let encode = 12 * millisecond
  // Bytes a changed pixel costs at QP 30, about what a scroll of text costs.
  private static let cost = 0.02

  var bytesPerSecond: Double
  var oneWay: UInt64
  var pixels = 3024 * 1964
  /// The radio, both ways, when the link is Wi-Fi.
  var radio: Radio?
  /// The link's rate from this many seconds into the scroll on, as a link that becomes slow or full.
  var slows: (after: UInt64, bytesPerSecond: Double)?

  /// Scrolls `changed` pixels every capture for `seconds`, after a still moment, then holds still, and reports the
  /// last part of the scroll and how soon the still picture went sharp.
  ///
  /// - Parameters:
  ///   - changed: The pixels each capture changes.
  ///   - seconds: How long the scroll lasts.
  /// - Returns: The run, measured over the scroll's second half, once the link has been learned.
  func scroll(changed: Int, seconds: UInt64) -> Run {
    var schedule = FrameSchedule(pixels: pixels)
    var queue: [(at: UInt64, order: Int, event: Event)] = []
    var order = 0
    func push(_ at: UInt64, _ event: Event) {
      order += 1
      queue.append((at, order, event))
    }
    let start: UInt64 = 1_000 * Self.millisecond
    let end = start + seconds * 1_000 * Self.millisecond
    for capture in stride(from: start, to: end, by: Int(Self.captureEvery)) {
      push(capture, .capture)
    }
    for probe in stride(from: start, to: end + 3_000 * Self.millisecond, by: Int(Self.probeEvery)) {
      push(probe, .probe)
    }
    let forth = radio?.releases(to: end + 10_000 * Self.millisecond, way: 1) ?? []
    let back = radio?.releases(to: end + 10_000 * Self.millisecond, way: 2) ?? []
    let slowsAt = slows.map { start + $0.after * 1_000 * Self.millisecond }
    func rate(at now: UInt64) -> Double {
      guard let slows, let slowsAt, now >= slowsAt else {
        return bytesPerSecond
      }
      return slows.bytesPerSecond
    }
    var encoding: (id: UInt32, capturedAt: UInt64, qp: UInt8, key: Bool, sharpening: Bool)?
    var newestAt = start
    var ids: UInt32 = 0
    var linkFree: UInt64 = 0
    var out: Set<UInt32> = []
    var sent: [Sent] = []
    // One wake-up at a time, as the picture keeps one timer: an earlier moment replaces a later one.
    var wake: UInt64?
    func proceed(_ now: UInt64) {
      guard encoding == nil else {
        return
      }
      switch schedule.next(at: now) {
      case .new(let qp, let key):
        ids &+= 1
        encoding = (ids, newestAt, qp, key, false)
        push(now + Self.encode, .encoded)
      case .sharpen(let qp):
        ids &+= 1
        encoding = (ids, now, qp, false, true)
        push(now + Self.encode, .encoded)
      case .wait(let until):
        if let until, wake.map({ until < $0 }) ?? true {
          wake = until
          push(until, .wake)
        }
      }
    }
    while let index = queue.indices.min(by: { (queue[$0].at, queue[$0].order) < (queue[$1].at, queue[$1].order) }) {
      let (now, _, event) = queue.remove(at: index)
      switch event {
      case .capture:
        newestAt = now
        schedule.captured(changed: changed, at: now)
        proceed(now)
      case .wake:
        guard wake == now else {
          continue
        }
        wake = nil
        proceed(now)
      case .encoded:
        guard let frame = encoding else {
          continue
        }
        encoding = nil
        let area = frame.key ? pixels : changed
        let bytes = Int(300 + Double(area) * Self.cost * pow(1.55, (30 - Double(frame.qp)) / 6))
        let ahead = out.count
        schedule.encoded(
          id: frame.id,
          bytes: bytes,
          qp: frame.qp,
          changed: area,
          sharpened: frame.sharpening,
          key: frame.key,
          at: now
        )
        out.insert(frame.id)
        let departs = max(now, linkFree)
        linkFree = departs + UInt64(Double(bytes) / rate(at: departs) * 1e9)
        let arrives = Self.across(linkFree + oneWay, forth)
        sent.append(
          Sent(
            capturedAt: frame.capturedAt,
            arrived: arrives,
            qp: frame.qp,
            sharpening: frame.sharpening,
            rate: schedule.linkRate,
            delivered: schedule.delivered ?? 0,
            ahead: ahead
          )
        )
        push(Self.across(arrives + oneWay, back), .acknowledged(id: frame.id, received: arrives))
        proceed(now)
      case .acknowledged(let id, let received):
        out.remove(id)
        schedule.acknowledged(id, received: received, at: now)
        proceed(now)
      case .probe:
        let reaches = Self.across(max(now, linkFree) + oneWay, forth)
        push(Self.across(reaches + oneWay, back), .probed(sent: now, reached: reaches))
      case .probed(let sentAt, let reached):
        schedule.probed(now - sentAt, oneWay: reached - sentAt, at: now)
        proceed(now)
      }
    }
    let half = start + (end - start) / 2
    let measured = sent.filter { !$0.sharpening && $0.capturedAt >= half && $0.capturedAt < end }
    let delays = measured.map { Double($0.arrived - $0.capturedAt) / 1e6 }
    let last = measured.filter { $0.capturedAt + 1_000 * Self.millisecond >= end }
    let sharp = sent.first { $0.sharpening && $0.capturedAt >= end && $0.qp <= Sharpening.sharp }
    return Run(
      framesPerSecond: Double(measured.count) / (Double(end - half) / 1e9),
      delay: Self.median(delays) ?? .infinity,
      lastDelay: Self.median(last.map { Double($0.arrived - $0.capturedAt) / 1e6 }) ?? .infinity,
      worstDelay: delays.max() ?? .infinity,
      qp: Self.median(measured.map { Int($0.qp) }) ?? Int(QualityRule.coarsest),
      rate: Self.median(measured.map(\.rate)) ?? 0,
      delivered: Self.median(measured.map(\.delivered)) ?? 0,
      ahead: Self.median(measured.map(\.ahead)) ?? 0,
      sharpAfter: sharp.map { Double($0.arrived - end) / 1e6 }
    )
  }

  // When what reaches the radio at `at` gets across: at its next release, or at once without a radio.
  private static func across(_ at: UInt64, _ releases: [UInt64]) -> UInt64 {
    var low = 0
    var high = releases.count
    while low < high {
      let middle = (low + high) / 2
      if releases[middle] < at {
        low = middle + 1
      } else {
        high = middle
      }
    }
    return low < releases.count ? releases[low] : at
  }

  private static func median<Value: Comparable>(_ values: [Value]) -> Value? {
    let sorted = values.sorted()
    return sorted.isEmpty ? nil : sorted[sorted.count / 2]
  }
}
