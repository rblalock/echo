/// Sharpen when still: once the picture has stopped changing, the parts last sent coarser than QP 22 go again,
/// finer, a step at a time, each step no more than 150 ms of the link and at least `leastGain` finer; a second after
/// the picture last went coarse, whatever small changes came since (a blinking caret, a clock), on to the finest,
/// as far as such a step fits. Text must end up readable, so a picture still not sharp then goes to sharp in one step;
/// a slow link stays there rather than send one to the finest so large it holds the next keystroke back.
/// A new picture always goes before the next step, and waits at most for the step being sent.
struct Sharpening {
  // Long enough that ordinary typing (125–250 ms between keys) doesn't start it, short enough that a pause reads sharp.
  static let stillFor: UInt64 = 300_000_000
  // After this long still, the picture goes on from sharp to the finest the codec gives.
  static let longStill: UInt64 = 1_000_000_000
  // QP 22 is sharp text: 40 dB at 4:4:4 in the codec probe.
  static let sharp: UInt8 = 22
  // A step delays a new picture by at most this long. The codec probe's dense screen sharpened from QP 36 to 22 in two
  // steps of 313 and 349 KB: within 150 ms each at 2 MB/s and above, which is what sharp text in 0.5 s there needs.
  // Real desktops cost less, and the steps' own sizes teach the cost.
  static let stepBudget: UInt64 = 150_000_000

  // A step finer by less is barely seen and keeps the link busy for nothing.
  private static let leastGain: UInt8 = 4

  /// The coarsest quantizer any part of the picture was last sent at, and how much of it.
  private(set) var coarse: (qp: UInt8, area: Int)?
  /// When a part of the picture last went coarse, which the second's wait for the finest counts from.
  private(set) var coarseAt: UInt64 = 0

  /// A new picture went at `qp`, covering `area` pixels; coarse parts add up, sharp ones leave earlier coarse parts
  /// coarse.
  ///
  /// - Parameters:
  ///   - qp: Its quantizer.
  ///   - area: The pixels it changed.
  ///   - pixels: The whole picture's pixels.
  ///   - at: When it went.
  mutating func sent(qp: UInt8, area: Int, of pixels: Int, at: UInt64) {
    guard qp > Self.sharp else {
      return
    }
    coarseAt = at
    // Parts already sharpened to QP 22 stay out: only the new coarse area needs going over again.
    let earlier: (qp: UInt8, area: Int) = coarse.flatMap { $0.qp > Self.sharp ? $0 : nil } ?? (qp, 0)
    coarse = (max(qp, earlier.qp), min(pixels, earlier.area + area))
  }

  /// A sharpening step went at `qp`: the coarse parts are now that fine.
  ///
  /// - Parameter qp: Its quantizer.
  mutating func stepped(to qp: UInt8) {
    guard let coarse else {
      return
    }
    // At the finest, nothing is left to do: no more wake-ups for it.
    self.coarse = qp > QualityRule.finest ? (qp, coarse.area) : nil
  }

  /// The quantizer of the next step, or nil when the picture is as sharp as it should be after `still` of stillness.
  ///
  /// - Parameters:
  ///   - still: How long the picture has been still.
  ///   - now: Host time, for how long ago it last went coarse.
  ///   - quality: What frames cost now.
  ///   - bytesPerSecond: The link's rate.
  /// - Returns: A finer quantizer: the finest whose step fits the budget; after a second still, sharp when none does;
  ///   nil when it is as sharp as it should be.
  func next(still: UInt64, now: UInt64, quality: QualityRule, bytesPerSecond: Int) -> UInt8? {
    guard still >= Self.stillFor, let coarse else {
      return nil
    }
    let long = now >= coarseAt + Self.longStill
    let target = long ? QualityRule.finest : Self.sharp
    guard coarse.qp >= target + Self.leastGain else {
      return nil
    }
    // Going finer costs about the whole size at the new quantizer (36 to 28: 313 KB, against 172 KB for the
    // difference of the two sizes, in the codec probe).
    let budget = Double(bytesPerSecond) * Double(Self.stepBudget) / 1_000_000_000
    let finer = target...(coarse.qp - Self.leastGain)
    let fits = finer.first { quality.predicted(changed: coarse.area, qp: $0) <= budget }
    return fits ?? (long && coarse.qp >= Self.sharp + Self.leastGain ? Self.sharp : nil)
  }
}
