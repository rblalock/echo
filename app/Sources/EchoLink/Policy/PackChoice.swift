import EchoWire

/// How one transfer's blocks are packed: as they are, with LZFSE, or with LZMA on top, by what each method costs on
/// this Mac against what the link would spend on the block.
///
/// A method is tried only when it takes at most half the time the link needs for the block as it stands: as it is
/// for LZFSE, as LZFSE left it for LZMA. So packing is never the slower of the two, and LZMA is asked for more exactly
/// where LZFSE already did well. LZFSE's result stands when it saves one part in 32, and only then is LZMA tried;
/// LZMA's stands when it is smaller still.
///
/// The link's speed is the side pace's rate, which the sender never passes. Each method's speed is measured here, in
/// this transfer, as wall time, so a busy or slower Mac shows up as it is; a method the rule skips is tried again now
/// and then, so one slow measurement doesn't turn it off for good.
struct PackChoice: Sendable, Equatable {
  // The share of the link's time a method may take; the rest is room for a measurement that is off, and for the
  // picture.
  static let share = 0.5
  // LZFSE packed code at 195 MB/s and a log at 404 MB/s, in blocks of 1 MiB (M5 Pro, macOS 27).
  static let lzfseGuess = 300_000_000.0
  // LZMA packed code at 11.8 MB/s here, its slowest, and a video at 18.4: about 8 is what a Mac half as fast makes of
  // the video. Low on purpose: a guess too high costs one block of LZMA with nothing to overlap it.
  static let lzmaGuess = 8_000_000.0
  // A block saves at least this part of itself to go packed, and only then is LZMA tried: on 13 files in blocks of
  // 1 MiB, where LZFSE saved less, LZMA saved 3% or more on one block of a HEIC and 10 of a video's 60, nowhere else.
  private static let leastSaving = 32

  // A method the rule skips is tried anyway once it skipped this many blocks in a row, and measured again: one slow
  // measurement, a block made while the Mac was busy or the maker was pre-empted at utility priority, would otherwise
  // turn it off for the rest of the transfer. Each retry that finds it still too slow doubles the wait for the next, so
  // a Mac that truly is spends a block's making on it after 8 blocks, 24, 56 and so on: every 8th block cost a fast
  // link a third of its time when LZFSE ran at a fifth of this Mac's speed (modelled at 150 MB/s).
  static let retryAfter = 8

  // What this transfer knows of one method.
  private struct Measure: Sendable, Equatable {
    // Bytes in, a second: the guess until it was measured.
    var speed: Double
    var measured = false
    // Blocks the rule skipped it on in a row, and how many it may skip before a retry.
    var skipped = 0
    var patience = PackChoice.retryAfter
  }

  private var measures: [FileMethod: Measure]

  /// A transfer about to start, with each method's speed at its guess.
  ///
  /// - Parameters:
  ///   - lzfse: LZFSE's first speed, in bytes in a second.
  ///   - lzma: LZMA's first speed, in bytes in a second.
  init(lzfse: Double = Self.lzfseGuess, lzma: Double = Self.lzmaGuess) {
    measures = [.lzfse: Measure(speed: lzfse), .lzma: Measure(speed: lzma)]
  }

  /// The most bytes a block of `count` bytes may pack to and go packed.
  ///
  /// - Parameter count: The block's bytes.
  /// - Returns: At most `count`, less one part in 32, and less at least one byte.
  static func most(for count: Int) -> Int {
    count - max(1, count / leastSaving)
  }

  /// A method's speed now: its guess until it was measured.
  ///
  /// - Parameter method: The method.
  /// - Returns: Bytes in, a second.
  func speed(of method: FileMethod) -> Double {
    measure(method).speed
  }

  /// Whether a method is worth trying on a block.
  ///
  /// - Parameters:
  ///   - method: The method.
  ///   - count: The block's bytes, which the method takes in.
  ///   - standing: What the block takes on the wire if the method isn't used.
  ///   - rate: The link's speed, in bytes a second.
  /// - Returns: Whether the method takes at most half the link's time for `standing`.
  func tries(_ method: FileMethod, on count: Int, standing: Int, at rate: Int) -> Bool {
    Double(count) * Double(rate) <= Self.share * Double(standing) * speed(of: method)
  }

  /// A method took this long on this many bytes: the first measurement replaces the guess, and each one after counts
  /// half.
  ///
  /// - Parameters:
  ///   - method: The method.
  ///   - bytes: The bytes it took in.
  ///   - duration: How long the call took.
  mutating func took(_ method: FileMethod, bytes: Int, in duration: Duration) {
    var known = measure(method)
    let now = Double(bytes) / max(duration / .seconds(1), 1e-9)
    known.speed = known.measured ? (known.speed + now) / 2 : now
    known.measured = true
    measures[method] = known
  }

  /// Packs a block as the rule says, timing each method it tries.
  ///
  /// - Parameters:
  ///   - count: The block's bytes.
  ///   - rate: The link's speed, in bytes a second.
  ///   - pack: Packs the block with a method into at most the given bytes, nil when it doesn't fit, and says how long
  ///     the call took.
  /// - Returns: The method and the packed bytes that stand; nil for the block to go as it is.
  mutating func pick<Packed: Collection>(
    _ count: Int,
    at rate: Int,
    pack: (FileMethod, Int) -> (packed: Packed?, took: Duration)
  ) -> (method: FileMethod, packed: Packed)? {
    guard due(.lzfse, on: count, standing: count, at: rate) else {
      return nil
    }
    let fast = pack(.lzfse, Self.most(for: count))
    took(.lzfse, bytes: count, in: fast.took)
    guard let packed = fast.packed else {
      return nil
    }
    guard due(.lzma, on: count, standing: packed.count, at: rate) else {
      return (.lzfse, packed)
    }
    let small = pack(.lzma, packed.count - 1)
    took(.lzma, bytes: count, in: small.took)
    return small.packed.map { (.lzma, $0) } ?? (.lzfse, packed)
  }

  // Whether a method is tried on this block: as the rule says, or as a retry once the rule skipped it as many blocks
  // in a row as its patience, which starts at ``retryAfter`` and doubles with each retry until the rule tries it again.
  private mutating func due(_ method: FileMethod, on count: Int, standing: Int, at rate: Int) -> Bool {
    var known = measure(method)
    defer { measures[method] = known }
    if tries(method, on: count, standing: standing, at: rate) {
      known.skipped = 0
      known.patience = Self.retryAfter
      return true
    }
    known.skipped += 1
    guard known.skipped > known.patience else {
      return false
    }
    known.skipped = 0
    known.patience *= 2
    return true
  }

  private func measure(_ method: FileMethod) -> Measure {
    measures[method] ?? Measure(speed: method == .lzfse ? Self.lzfseGuess : Self.lzmaGuess)
  }
}
