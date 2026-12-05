/// What the shared Mac sends next, and at what quality: the rules together, as values, so they can be tested without
/// a screen or an encoder. `Picture` asks it and does what it says.
///
/// A new picture goes when the window lets it, at the finest quantizer that fits; while none is waiting, a still
/// picture is sharpened. One encode is out at a time, since a second would only wait inside the encoder.
struct FrameSchedule {
  /// What to do now.
  enum Step: Equatable {
    /// Encode the newest picture.
    case new(qp: UInt8, key: Bool)
    /// Encode the last picture again, finer.
    case sharpen(qp: UInt8)
    /// Nothing until then, or until something happens when nil.
    case wait(until: UInt64?)
  }

  private var pacer = Pacer()
  private var quality = QualityRule()
  private var sharpening = Sharpening()
  private var pixels: Int
  private var waiting: Int?
  private var lastNew: UInt64 = 0
  private var encoding = false
  private(set) var keyNext = true
  // Kept for the next session, which hasn't said what it shows.
  private var held = false

  /// The link's rate as it is believed now, in bytes a second.
  var linkRate: Int {
    pacer.link.bytesPerSecond
  }

  /// The rate the viewer received at, once a span has been timed, in bytes a second.
  var delivered: Int? {
    pacer.link.delivered
  }

  /// How many times a queue or a full link has cut the rate.
  var cuts: Int {
    pacer.link.cuts
  }

  /// The path's round trip with no queue, once measured.
  var roundTrip: UInt64? {
    pacer.roundTripBase
  }

  /// The round trip a probe usually takes, once measured.
  var usualRoundTrip: UInt64? {
    pacer.roundTripUsual
  }

  /// Creates the schedule for a stream.
  ///
  /// - Parameter pixels: The picture's size in pixels.
  init(pixels: Int) {
    self.pixels = pixels
  }

  /// Starts over for a new stream: its first frame decodes alone and no frame of the old one counts, but what was
  /// learned of the link and of what frames cost holds, so the new picture starts at the quality the link allows.
  ///
  /// - Parameter pixels: The new picture's size in pixels.
  mutating func restart(pixels: Int) {
    var next = FrameSchedule(pixels: pixels)
    next.pacer = pacer
    next.pacer.restarted()
    next.quality = quality
    self = next
  }

  /// The picture is kept for the same viewer's next session, on a new link: nothing goes until that session says what
  /// it shows, the frames still out on the old link count no more, and what was learned of the link holds.
  mutating func linkChanged() {
    pacer.linkChanged()
    held = true
  }

  /// The session the picture was kept for says what it shows: its first frame is a key frame, as it has none of what
  /// went before.
  mutating func viewerShows() {
    guard held else {
      return
    }
    held = false
    keyNext = true
  }

  /// One of this Mac's clock probes came back, which times the path to the viewer.
  ///
  /// - Parameters:
  ///   - ns: Its round trip, without the time the viewer held it.
  ///   - oneWay: From when it left, on this Mac's clock, to when it arrived, on the viewer's.
  ///   - at: When it came back.
  mutating func probed(_ ns: UInt64, oneWay: UInt64, at: UInt64) {
    pacer.probed(ns, oneWay: oneWay, at: at)
  }

  /// A newer picture is waiting; what changed adds up until one goes.
  ///
  /// - Parameters:
  ///   - changed: The pixels that changed.
  ///   - at: Host time.
  mutating func captured(changed: Int, at: UInt64) {
    waiting = min(pixels, (waiting ?? 0) + changed)
    // A key frame starts nothing: the picture it carries is the same, and sharpening it waits only from its own going
    // coarse, so a connect or a resize shows sharp as soon as the link allows.
    if !keyNext {
      lastNew = at
    }
  }

  /// The next frame must decode alone, and goes even when nothing changed, as on a still screen the viewer would
  /// otherwise wait for something to move.
  mutating func requestKeyFrame() {
    keyNext = true
    waiting = waiting ?? 0
  }

  /// Decides what to do now; a step it returns counts as encoding until
  /// ``encoded(id:bytes:qp:changed:sharpened:key:at:)`` or ``failed(_:changed:)``.
  ///
  /// - Parameter now: Host time.
  /// - Returns: The step.
  mutating func next(at now: UInt64) -> Step {
    guard !encoding, !held else {
      return .wait(until: nil)
    }
    let rate = pacer.link.bytesPerSecond
    if let changed = waiting {
      let area = keyNext ? pixels : changed
      let qp =
        keyNext
        ? quality.keyQP(pixels: pixels, bytesPerSecond: rate) : quality.qp(changed: changed, bytesPerSecond: rate)
      guard pacer.mayEncode(quality.predicted(changed: area, qp: qp), at: now) else {
        return .wait(until: pacer.nextOverdue(after: now))
      }
      encoding = true
      waiting = nil
      defer { keyNext = false }
      return .new(qp: qp, key: keyNext)
    }
    let still = now > lastNew ? now - lastNew : 0
    // A still picture adds nothing to a queue and finds nothing to probe for: its steps go at what the link carries.
    if let qp = sharpening.next(still: still, now: now, quality: quality, bytesPerSecond: pacer.link.carried),
      let area = sharpening.coarse?.area,
      pacer.mayEncode(quality.predicted(changed: area, qp: qp), at: now)
    {
      encoding = true
      return .sharpen(qp: qp)
    }
    return .wait(until: wakeUp(still: still, now: now))
  }

  /// The encoder made the frame of the last step.
  ///
  /// - Parameters:
  ///   - id: Its ID.
  ///   - bytes: Its size.
  ///   - qp: Its quantizer.
  ///   - changed: The pixels a new picture changed; a sharpening step covers the coarse area.
  ///   - sharpened: Whether it was a sharpening step.
  ///   - key: Whether it decodes alone, and so covers the whole picture.
  ///   - at: When it left.
  mutating func encoded(id: UInt32, bytes: Int, qp: UInt8, changed: Int, sharpened: Bool, key: Bool, at: UInt64) {
    encoding = false
    pacer.sent(id, bytes: bytes, at: at)
    if sharpened {
      quality.learn(bytes: bytes, changed: sharpening.coarse?.area ?? 0, qp: qp)
      sharpening.stepped(to: qp)
    } else {
      let area = key ? pixels : changed
      // A key frame costs more than changes over the same area; it would teach the cost of something else.
      if !key {
        quality.learn(bytes: bytes, changed: area, qp: qp)
      }
      sharpening.sent(qp: qp, area: area, of: pixels, at: at)
    }
  }

  /// The encoder dropped the frame of the last step; a new picture waits again, unless a newer one took its place.
  ///
  /// - Parameters:
  ///   - step: The step that failed.
  ///   - changed: What its picture changed.
  mutating func failed(_ step: Step, changed: Int) {
    encoding = false
    if case .new(_, let key) = step {
      waiting = min(pixels, (waiting ?? 0) + changed)
      keyNext = keyNext || key
    }
  }

  /// A frame never left: it stops counting, and the next frame decodes alone, since the viewer's reference moved on
  /// without it.
  ///
  /// - Parameter id: Its ID.
  mutating func dropped(_ id: UInt32) {
    // As for a key frame asked for: it goes even if the screen is still.
    waiting = waiting ?? 0
    pacer.dropped(id)
    keyNext = true
  }

  /// The link took a frame only after a wait: its own queue is full.
  ///
  /// - Parameter at: When, in host time.
  mutating func blocked(at: UInt64) {
    pacer.blocked(at: at)
  }

  /// Side bytes left on the link beside the frames, which count in what it delivers.
  ///
  /// - Parameters:
  ///   - bytes: How many.
  ///   - at: When they left, in host time.
  mutating func sideSent(_ bytes: Int, at: UInt64) {
    pacer.sideSent(bytes, at: at)
  }

  /// The viewer received a frame.
  ///
  /// - Parameters:
  ///   - id: Its ID.
  ///   - received: When, on the viewer's clock.
  ///   - at: When the acknowledgement arrived here.
  /// - Returns: Since when the link had been stalled, when this ends a stall.
  @discardableResult
  mutating func acknowledged(_ id: UInt32, received: UInt64, at: UInt64) -> UInt64? {
    pacer.acknowledged(id, received: received, at: at)
  }

  // The earliest moment the answer can change without anything happening: a frame turning overdue, or the picture
  // having been still long enough to sharpen.
  private func wakeUp(still: UInt64, now: UInt64) -> UInt64? {
    var moments = [pacer.nextOverdue(after: now)].compactMap { $0 }
    if sharpening.coarse != nil {
      if still < Sharpening.stillFor {
        moments.append(now + Sharpening.stillFor - still)
      }
      let long = sharpening.coarseAt + Sharpening.longStill
      if now < long {
        moments.append(long)
      }
    }
    return moments.min()
  }
}
