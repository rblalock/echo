import Foundation

/// The quantizer for a new picture: the finest from 18 to 44 whose predicted size fits one 60 Hz slot of the link, so a
/// scroll on a link that limits it still moves at up to 60 frames a second, a little coarser, and sharpens once still.
/// A typed letter changes little and goes sharp at once; a whole new screen goes coarser and arrives quickly.
///
/// A frame's size is predicted as a fixed part plus a cost per changed pixel, scaled by the quantizer. The cost is
/// learned from real frames, slowly and within bounds, so one odd frame can't swing the next choice.
struct QualityRule {
  static let finest: UInt8 = 18
  static let coarsest: UInt8 = 44
  // A key frame that wouldn't fit its slot even at 44 goes coarser, to the codec's own limit, so a slow link queues
  // about half as much of it: the codec probe's key frame of a dense 3456×2234 screen cost 221 KB at QP 42 and 115 KB
  // at 48. Sharpening brings it sharp once the picture is still.
  static let keyCoarsest: UInt8 = 51
  // One slot at 60 Hz: a frame that fits arrives within a frame's time at the link's rate. Replayed against modelled
  // links, 30 Hz slots held a link-limited scroll to about 31 frames a second, 60 Hz slots to about 51, a little
  // coarser.
  static let slotsPerSecond = 60.0
  // Bytes a frame costs whatever changed: headers and the unchanged blocks (typing at QP 36 cost 2.5 KB, and a 1-pixel
  // change still a few hundred bytes, in the codec probe).
  static let floor = 300.0
  // Bytes per changed pixel at QP 30: a whole new screen cost 275 KB over 3456×2234 in the codec probe, and a full
  // scroll 288 KB on a second Mac.
  static let startingCost = 0.036
  // Six QP steps finer cost about 1.55 times the bytes: 1.81, 1.64 and 1.49 for a new screen from QP 36 to 18, and
  // 1.55, 1.43 and 1.35 for a key frame, in the codec probe.
  private static let growth = 1.55
  private static let reference = 30.0
  // The cost stays within what the probe saw for real content, from sparse typing to dense coloured text.
  private static let costs = 0.0005...0.08
  // Frames that changed fewer pixels are mostly the fixed part and say little about the cost per pixel.
  private static let smallest = 10_000
  // A tenth of each new frame's evidence, in the log domain: a run of frames moves the cost, one frame doesn't.
  private static let learning = 0.1
  // A frame that cost twice the prediction or more, as a scroll after typing in a window that reports itself wholly
  // changed, teaches fast: otherwise the next frames are sized several slots long and the scroll stutters.
  private static let catchUp = 0.6
  // A prediction this small at the finest QP goes at the finest QP whatever the link: it is a typed letter.
  private static let alwaysSharp = 4_000.0

  private var cost = startingCost

  /// The quantizer for a picture.
  ///
  /// - Parameters:
  ///   - changed: The pixels that changed; the whole picture for a key frame.
  ///   - bytesPerSecond: The link's rate.
  /// - Returns: The quantizer.
  func qp(changed: Int, bytesPerSecond: Int) -> UInt8 {
    if predicted(changed: changed, qp: Self.finest) <= Self.alwaysSharp {
      return Self.finest
    }
    let budget = Double(bytesPerSecond) / Self.slotsPerSecond
    let range = Self.finest...Self.coarsest
    return range.first { predicted(changed: changed, qp: $0) <= budget } ?? Self.coarsest
  }

  /// The quantizer for a key frame: as for a whole new picture, but past ``coarsest`` up to ``keyCoarsest`` when even
  /// that wouldn't fit a slot.
  ///
  /// - Parameters:
  ///   - pixels: The picture's size in pixels.
  ///   - bytesPerSecond: The link's rate.
  /// - Returns: The quantizer.
  func keyQP(pixels: Int, bytesPerSecond: Int) -> UInt8 {
    let qp = qp(changed: pixels, bytesPerSecond: bytesPerSecond)
    guard qp == Self.coarsest else {
      return qp
    }
    let budget = Double(bytesPerSecond) / Self.slotsPerSecond
    let range = Self.coarsest...Self.keyCoarsest
    return range.first { predicted(changed: pixels, qp: $0) <= budget } ?? Self.keyCoarsest
  }

  /// The predicted size of a picture.
  ///
  /// - Parameters:
  ///   - changed: The pixels that changed.
  ///   - qp: The quantizer.
  /// - Returns: Its size in bytes.
  func predicted(changed: Int, qp: UInt8) -> Double {
    Self.floor + Double(changed) * cost * Self.scale(qp)
  }

  /// Learns from a frame the encoder made.
  ///
  /// - Parameters:
  ///   - bytes: Its size.
  ///   - changed: The pixels it covered.
  ///   - qp: Its quantizer.
  mutating func learn(bytes: Int, changed: Int, qp: UInt8) {
    guard changed >= Self.smallest else {
      return
    }
    let seen = max(1, Double(bytes) - Self.floor) / Double(changed) / Self.scale(qp)
    let bounded = min(max(seen, Self.costs.lowerBound), Self.costs.upperBound)
    let rate = bounded >= cost * 2 ? Self.catchUp : Self.learning
    cost = exp(log(cost) + (log(bounded) - log(cost)) * rate)
  }

  private static func scale(_ qp: UInt8) -> Double {
    pow(growth, (reference - Double(qp)) / 6)
  }
}
