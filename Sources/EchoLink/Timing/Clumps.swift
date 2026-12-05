/// How frames clumped: each closer than a few milliseconds to the one before came with it, as Wi-Fi delivers them.
/// The shared Mac counts frames as they leave and the viewer as they arrive, both with this, so the two logs read side
/// by side tell clumps made on the shared Mac from clumps made on the way.
public struct Clumps: Sendable {
  // Frames closer than this came together: a frame is never encoded sooner than a 60 Hz capture after the last.
  private static let together: UInt64 = 4_000_000
  private static let largest = 4

  // Clumps that ended, by size: one alone, two, three, four or more.
  private var ended = [Int](repeating: 0, count: largest)
  private var run = 0
  private var last: UInt64?

  /// No frames yet.
  public init() {}

  /// A frame came, or left.
  ///
  /// - Parameter at: Host time.
  public mutating func add(at: UInt64) {
    if let last, at > last, at - last >= Self.together {
      ended[min(run, Self.largest) - 1] += 1
      run = 0
    }
    run += 1
    last = at
  }

  /// The clumps that ended since this was last asked, by size, one alone to four or more, as "2/1/0/0"; the counts
  /// start over, and a clump still going counts next time.
  public mutating func take() -> String {
    let sizes = ended.map(String.init)
      .joined(separator: "/")
    ended = [Int](repeating: 0, count: Self.largest)
    return sizes
  }
}
