/// The frames on their way and whether another may go: only while what is unacknowledged, with the new frame, stays
/// within about 40 ms of the link plus its round trip, which keeps a link busy across the trip without building a
/// queue, so a slow link lowers the frame rate and a long one doesn't. While a frame has gone overdue and nothing has
/// been acknowledged since, the link is stalled, and frames go one at a time, so little is sent into it. A frame may
/// always go when none is out.
///
/// The viewer acknowledges a frame when it arrives, so the window opens again after one trip each way, not after the
/// viewer has decoded and shown it.
struct Pacer {
  // Two frames at 60 Hz and a little beyond the round trip, so a frame is always arriving as the last is
  // acknowledged; until a probe has timed the round trip, that alone.
  static let window: UInt64 = 40_000_000
  // A frame this small, a typed letter or the caret, may go behind what is out, so a key typed while a large frame is
  // on its way shows without waiting for it; at most `smallAhead` such go at once.
  static let small = 4_000.0
  private static let smallAhead = 2
  private static let smallOut = 6_000
  // A frame not acknowledged in a second counts as gone: the stream is reliable, so only a stalled viewer or a broken
  // connection does this, and the picture must not wait on it.
  static let overdue: UInt64 = 1_000_000_000

  private struct Out {
    let id: UInt32
    let bytes: Int
    let sentAt: UInt64
    // Bytes already on their way when it left, which it waited behind on the wire.
    let ahead: Int
  }

  private var out: [Out] = []
  // A frame went overdue and nothing has been acknowledged since: the link is stalled.
  private var stalled = false
  private var lastArrival: (received: UInt64, at: UInt64)?
  private(set) var link = LinkEstimate()
  private var roundTrip = RoundTrip()

  /// The path's round trip with no queue, once a probe has measured it.
  var roundTripBase: UInt64? {
    roundTrip.base
  }

  /// Bytes sent and not yet acknowledged, leaving out frames now overdue.
  ///
  /// - Parameter now: Host time.
  /// - Returns: The bytes.
  func inFlight(at now: UInt64) -> Int {
    out.filter { $0.sentAt + Self.overdue >= now }
      .reduce(0) { $0 + $1.bytes }
  }

  /// Whether a frame of about `bytes` may be encoded now.
  ///
  /// - Parameters:
  ///   - bytes: Its predicted size.
  ///   - now: Host time.
  /// - Returns: Whether it may.
  func mayEncode(_ bytes: Double, at now: UInt64) -> Bool {
    let waiting = Double(inFlight(at: now))
    let window = Self.window + (roundTrip.base ?? 0)
    let isStalled = stalled || out.contains { $0.sentAt + Self.overdue < now }
    let fits = waiting + bytes <= Double(link.bytesPerSecond) * Double(window) / 1_000_000_000
    let small = bytes <= Self.small && out.filter { $0.bytes <= Self.smallOut }.count < Self.smallAhead
    return waiting == 0 || !isStalled && (fits || small)
  }

  /// One of this Mac's clock probes came back.
  ///
  /// - Parameters:
  ///   - ns: Its round trip, without the time the viewer held it.
  ///   - at: When it came back.
  mutating func probed(_ ns: UInt64, at: UInt64) {
    roundTrip.heard(ns, at: at)
  }

  /// A new stream: its frames start afresh, but what was learned of the link holds, so the new picture starts at the
  /// quality the link allows.
  mutating func restarted() {
    out = []
    lastArrival = nil
  }

  /// When the next frame out turns overdue after `now`, so the picture can go on if its acknowledgement never comes.
  /// One already overdue no longer counts, and a moment past would only wake the picture again at once.
  ///
  /// - Parameter now: Host time.
  /// - Returns: The moment, or nil when none is coming.
  func nextOverdue(after now: UInt64) -> UInt64? {
    out.map { $0.sentAt + Self.overdue }
      .filter { $0 > now }
      .min()
  }

  /// A frame left; frames now overdue are let go.
  ///
  /// - Parameters:
  ///   - id: Its ID.
  ///   - bytes: Its size on the wire.
  ///   - at: When it left.
  mutating func sent(_ id: UInt32, bytes: Int, at: UInt64) {
    if out.contains(where: { $0.sentAt + Self.overdue < at }) {
      stalled = true
    }
    out.removeAll { $0.sentAt + Self.overdue < at }
    out.append(Out(id: id, bytes: bytes, sentAt: at, ahead: inFlight(at: at)))
  }

  /// A frame that never left: it stops counting, and teaches the link nothing.
  ///
  /// - Parameter id: Its ID.
  mutating func dropped(_ id: UInt32) {
    out.removeAll { $0.id == id }
  }

  /// The link took a frame only after a wait: its own queue is full, so the rate is cut.
  ///
  /// - Parameter at: When, in host time.
  mutating func blocked(at: UInt64) {
    link.blocked(at: at)
  }

  /// The viewer received a frame.
  ///
  /// - Parameters:
  ///   - id: Its ID.
  ///   - received: When it arrived, on the viewer's clock.
  ///   - at: When the acknowledgement arrived, on this Mac's clock.
  mutating func acknowledged(_ id: UInt32, received: UInt64, at: UInt64) {
    // An unknown frame changes nothing, and an overdue one, which waited out a stall, teaches the link nothing.
    guard let index = out.firstIndex(where: { $0.id == id }) else {
      return
    }
    let frame = out.remove(at: index)
    stalled = false
    guard frame.sentAt + Self.overdue >= at else {
      return
    }
    // The gap between two arrivals times the link only when this frame was already out as the previous one arrived,
    // so it followed it on the wire without the link idling.
    let gap = lastArrival.flatMap { previous in
      frame.sentAt < previous.at && received > previous.received ? received - previous.received : nil
    }
    let trip = at >= frame.sentAt ? at - frame.sentAt : 0
    link.add(
      Delivery(bytes: frame.bytes, ahead: frame.ahead, trip: trip, delay: received &- frame.sentAt, gap: gap),
      base: roundTrip.base,
      jitter: roundTrip.jitter,
      at: at
    )
    lastArrival = (received, at)
  }
}
