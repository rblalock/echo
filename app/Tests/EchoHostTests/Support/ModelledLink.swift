import Foundation

@testable import EchoHost

/// The schedule run against a modelled link, in host time: captures at 60 Hz, an encoder of fixed speed, a link of
/// fixed rate and one-way delay that sends frames in order, acknowledgements and clock probes coming back over the same
/// path. Deterministic, so a tuning change that costs frames or delay fails a test instead of being felt.
struct ModelledLink {
  /// How a run went.
  struct Run {
    /// New pictures that left in the measured window, a second's worth each.
    var framesPerSecond: Double
    /// The median time from capture to arrival, in milliseconds.
    var delay: Double
    /// The median quantizer of new pictures.
    var qp: Int
  }

  private enum Event {
    case capture
    case encoded
    case acknowledged(id: UInt32, received: UInt64)
    case probe
    case probed(sent: UInt64)
    case wake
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

  /// Scrolls `changed` pixels every capture for `seconds`, after a still moment, and reports the last part of it.
  ///
  /// - Parameters:
  ///   - changed: The pixels each capture changes.
  ///   - seconds: How long the scroll lasts.
  /// - Returns: The run, measured over its second half, once the link has been learned.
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
    for probe in stride(from: start, to: end, by: Int(Self.probeEvery)) {
      push(probe, .probe)
    }
    var encoding: (id: UInt32, capturedAt: UInt64, qp: UInt8, key: Bool, sharpening: Bool)?
    var newestAt = start
    var ids: UInt32 = 0
    var linkFree: UInt64 = 0
    var sent: [(capturedAt: UInt64, arrived: UInt64, qp: UInt8)] = []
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
        schedule.encoded(
          id: frame.id,
          bytes: bytes,
          qp: frame.qp,
          changed: area,
          sharpened: frame.sharpening,
          key: frame.key,
          at: now
        )
        let departs = max(now, linkFree)
        linkFree = departs + UInt64(Double(bytes) / bytesPerSecond * 1e9)
        let arrives = linkFree + oneWay
        if !frame.sharpening {
          sent.append((frame.capturedAt, arrives, frame.qp))
        }
        push(arrives + oneWay, .acknowledged(id: frame.id, received: arrives))
        proceed(now)
      case .acknowledged(let id, let received):
        schedule.acknowledged(id, received: received, at: now)
        proceed(now)
      case .probe:
        push(max(now, linkFree) + 2 * oneWay, .probed(sent: now))
      case .probed(let sentAt):
        schedule.probed(now - sentAt, at: now)
        proceed(now)
      }
    }
    let half = start + (end - start) / 2
    let measured = sent.filter { $0.capturedAt >= half && $0.capturedAt < end }
    let delays = measured.map { Double($0.arrived - $0.capturedAt) / 1e6 }
      .sorted()
    let qps = measured.map { Int($0.qp) }
      .sorted()
    return Run(
      framesPerSecond: Double(measured.count) / (Double(end - half) / 1e9),
      delay: delays.isEmpty ? .infinity : delays[delays.count / 2],
      qp: qps.isEmpty ? Int(QualityRule.coarsest) : qps[qps.count / 2]
    )
  }
}
