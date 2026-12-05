/// When a frame that didn't decode asks the shared Mac for a key frame, and when this Mac gives up on the picture.
///
/// A failed frame asks once, and again when the key frame that answered fails too, so a lost picture comes back; five
/// failed key frames in one stream mean this Mac can't decode it. The count is kept per stream, read off the frames
/// themselves, so a new stream gets its own tries however its first frames and its start notice interleave.
struct KeyFrameTries: Equatable {
  /// What follows a frame that didn't decode.
  enum Step: Equatable {
    /// Nothing: a key frame was already asked for.
    case wait
    /// Ask for a key frame.
    case ask
    /// Give the picture up as one this Mac can't decode.
    case giveUp
  }

  // Failed key frames in one stream before the picture is given up.
  static let attempts = 5

  /// Whether frames wait for a key frame, after one that didn't decode: only a key frame is drawn meanwhile.
  private(set) var awaiting = false
  private var failed = 0
  private var generation: UInt32?

  /// A frame of `generation` arrived; a new stream starts its count afresh.
  ///
  /// - Parameter generation: The frame's stream.
  mutating func arrived(_ generation: UInt32) {
    if generation != self.generation {
      self.generation = generation
      failed = 0
    }
  }

  /// Whether a frame may be drawn.
  ///
  /// - Parameter isKey: Whether it is a key frame.
  /// - Returns: Whether it may.
  func draws(isKey: Bool) -> Bool {
    !awaiting || isKey
  }

  /// A frame decoded; a key frame ends the wait and the count.
  ///
  /// - Parameter isKey: Whether it is a key frame.
  mutating func decoded(isKey: Bool) {
    if isKey {
      awaiting = false
      failed = 0
    }
  }

  /// A frame didn't decode.
  ///
  /// - Parameter isKey: Whether it is a key frame.
  /// - Returns: What follows.
  mutating func failed(isKey: Bool) -> Step {
    guard !awaiting || isKey else {
      return .wait
    }
    failed += isKey ? 1 : 0
    awaiting = true
    return failed < Self.attempts ? .ask : .giveUp
  }
}
