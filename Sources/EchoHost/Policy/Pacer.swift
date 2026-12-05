/// The frames on their way and whether another may go: only while what is unacknowledged, with the new frame, stays
/// within about 40 ms of the link plus the round trip acknowledgements usually take, which keeps a link busy across the
/// trip without building a queue, so a slow link lowers the frame rate and a long one doesn't. While a frame has gone
/// overdue and nothing has been acknowledged since, the link is stalled, and frames go one at a time, so little is sent
/// into it. A frame may always go when none is out. While the link is probed for more, two frames of the size asked may
/// be out even beyond the window, so a link whose window holds one coarse frame can show it carries more (a modelled
/// 1.5 MB/s link 80 ms long was otherwise held at 250 KB/s); at other times a second frame larger than the window only
/// waits behind the first on the wire (a floor of two frames throughout took a scroll on a modelled 300 KB/s link from
/// 118 ms to 186 ms).
///
/// The viewer acknowledges a frame when it arrives, so the window opens again after one trip each way, not after the
/// viewer has decoded and shown it.
struct Pacer {
  // Two frames at 60 Hz and a little beyond the round trip, so a frame is always arriving as the last is
  // acknowledged; until a probe has timed the round trip, that alone.
  static let window: UInt64 = 40_000_000
  // The window spans the usual round trip, not the least: on a Mac on 2.4 GHz Wi-Fi acknowledgements took 80–110 ms
  // against a least of 5 ms, and a window of 40 ms and the least let one frame out per acknowledgement, 15–19 a second.
  // Never more than this, so a path that swings by seconds can't fill the link with seconds of frames. Replayed against
  // a modelled Wi-Fi whose probes usually took 140–300 ms: 150 ms held a 3 MB/s link to half its rate at times; 250 ms
  // left one 2.9 s behind at worst when its rate fell tenfold, against 2.4 s, and slowed a 300 KB/s one from 151 ms to
  // 170 ms.
  static let longestTrip: UInt64 = 200_000_000
  // While the link is probed, at least this many frames of the size asked may be out, so a link whose window holds
  // one frame larger than a 60 Hz slot can show it carries more.
  private static let leastFrames = 2.0
  // A frame this small, a typed letter or the caret, may go behind what is out, so a key typed while a large frame is
  // on its way shows without waiting for it; at most `smallAhead` such go at once.
  static let small = 4_000.0
  private static let smallAhead = 2
  private static let smallOut = 6_000
  // A frame not acknowledged in a second counts as gone: the stream is reliable, so only a stalled viewer, a broken
  // connection or a link whose rate just fell does this, and the picture must not wait on it.
  static let overdue: UInt64 = 1_000_000_000
  // A frame gone overdue is forgotten after this long: acknowledgements are reliable, so only a connection that broke
  // never sends its own.
  private static let forgotten: UInt64 = 10_000_000_000

  private struct Out {
    let id: UInt32
    let bytes: Int
    let sentAt: UInt64
    // Bytes already on their way when it left, which it waited behind on the wire.
    let ahead: Int
  }

  private var out: [Out] = []
  // Frames gone overdue and not yet acknowledged. They no longer hold the picture back, but are still ahead of every
  // new frame on the wire, and their acknowledgements still time the link: on a modelled Wi-Fi whose rate fell tenfold
  // frames queued for over a second, and leaving them out kept the rate believed fast, frames waiting 0.38 s at the
  // median one to three seconds on, against 0.12 s.
  private var gone: [Out] = []
  // When a frame went overdue that a later one left behind, nothing acknowledged since: the link is stalled, even once
  // that frame is gone.
  private var stalledFrom: UInt64?
  private(set) var link = LinkEstimate()
  private var roundTrip = RoundTrip()

  /// The path's round trip with no queue, once a probe has measured it.
  var roundTripBase: UInt64? {
    roundTrip.base
  }

  /// The round trip a probe usually takes, once one has been measured.
  var roundTripUsual: UInt64? {
    roundTrip.usual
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
    // The usual round trip only while frames wait for nothing of this Mac's: probes wait behind its frames too, so
    // once they do, a window as long as the round trip they show would only hold more of its own queue.
    let trip = link.hasRoom ? min(roundTrip.usual ?? 0, Self.longestTrip) : roundTrip.base ?? 0
    let isStalled = stalledSince(at: now) != nil
    let floor = link.isProbing ? bytes * Self.leastFrames : 0
    let room = max(Double(link.bytesPerSecond) * Double(Self.window + trip) / 1_000_000_000, floor)
    let small = bytes <= Self.small && out.filter { $0.bytes <= Self.smallOut }.count < Self.smallAhead
    return waiting == 0 || !isStalled && (waiting + bytes <= room || small)
  }

  /// Since when the link has been stalled, if it is: a frame went overdue then and nothing has been acknowledged
  /// since, so frames go one at a time.
  ///
  /// - Parameter now: Host time.
  /// - Returns: The moment, or nil.
  func stalledSince(at now: UInt64) -> UInt64? {
    let overdue = out.map { $0.sentAt + Self.overdue }
      .filter { $0 < now }
      .min()
    return stalledFrom ?? overdue
  }

  /// One of this Mac's clock probes came back.
  ///
  /// - Parameters:
  ///   - ns: Its round trip, without the time the viewer held it.
  ///   - oneWay: From when it left, on this Mac's clock, to when it arrived, on the viewer's.
  ///   - at: When it came back.
  mutating func probed(_ ns: UInt64, oneWay: UInt64, at: UInt64) {
    roundTrip.heard(ns, at: at)
    link.probed(oneWay: oneWay, at: at)
  }

  /// A new stream: its frames start afresh, but what was learned of the link holds, so the new picture starts at the
  /// quality the link allows.
  mutating func restarted() {
    out = []
    gone = []
  }

  /// The frames went over to a new link of the same viewer: those out on the old one, and its stall, count no more,
  /// and the link is learned afresh, as a new connection carries none of the old one's queue: new links after the
  /// stalls measured 200–700 KB/s at once, where the old ones had crawled at 52–86 KB/s.
  mutating func linkChanged() {
    out = []
    gone = []
    stalledFrom = nil
    link = LinkEstimate()
    roundTrip = RoundTrip()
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

  /// A frame left; frames now overdue are let go, though their bytes still count as ahead of it.
  ///
  /// - Parameters:
  ///   - id: Its ID.
  ///   - bytes: Its size on the wire.
  ///   - at: When it left.
  mutating func sent(_ id: UInt32, bytes: Int, at: UInt64) {
    stalledFrom = stalledSince(at: at)
    gone += out.filter { $0.sentAt + Self.overdue < at }
    gone.removeAll { $0.sentAt + Self.forgotten < at }
    out.removeAll { $0.sentAt + Self.overdue < at }
    let behind = gone.reduce(0) { $0 + $1.bytes }
    out.append(Out(id: id, bytes: bytes, sentAt: at, ahead: inFlight(at: at) + behind))
  }

  /// A frame that never left: it stops counting, and teaches the link nothing.
  ///
  /// - Parameter id: Its ID.
  mutating func dropped(_ id: UInt32) {
    out.removeAll { $0.id == id }
  }

  /// Side bytes left beside the frames, which the link estimate counts in what is delivered.
  ///
  /// - Parameters:
  ///   - bytes: How many.
  ///   - at: When they left, in host time.
  mutating func sideSent(_ bytes: Int, at: UInt64) {
    link.sideSent(bytes, at: at)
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
  /// - Returns: Since when the link had been stalled, when this ends a stall.
  @discardableResult
  mutating func acknowledged(_ id: UInt32, received: UInt64, at: UInt64) -> UInt64? {
    // An unknown frame changes nothing. One gone overdue still teaches the link: what held it up, a queue or a stall,
    // is what the estimate is for.
    let ended = stalledSince(at: at)
    let frame: Out
    if let index = out.firstIndex(where: { $0.id == id }) {
      frame = out.remove(at: index)
    } else if let index = gone.firstIndex(where: { $0.id == id }) {
      frame = gone.remove(at: index)
    } else {
      return nil
    }
    stalledFrom = nil
    let trip = at >= frame.sentAt ? at - frame.sentAt : 0
    link.add(Delivery(bytes: frame.bytes, ahead: frame.ahead, trip: trip, delay: received &- frame.sentAt), at: at)
    return ended
  }
}
