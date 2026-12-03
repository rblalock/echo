/// A scroll with its gesture's phase and momentum, so it feels the same on the shared Mac: in points from a trackpad
/// or Magic Mouse, in lines from a mouse wheel.
public struct Scroll: WireMessage {
  static let kind: UInt8 = 5
  /// The deltas are in hundredths of their unit, so a trackpad's fractions of a point aren't lost.
  public static let unit = 100.0

  /// Across, in hundredths; positive moves the content right, as `NSEvent.scrollingDeltaX` does.
  public let dx: Int32
  /// Down, in hundredths; positive moves the content down, as `NSEvent.scrollingDeltaY` does.
  public let dy: Int32
  /// Whether the deltas are lines, from a mouse wheel; points otherwise.
  public let lines: Bool
  /// The gesture's phase.
  public let phase: ScrollPhase
  /// The coasting's phase.
  public let momentum: ScrollMomentum
  /// When the viewer sent it, in nanoseconds of its host time: zero until ``InputMessage/stamped(_:)`` stamps it as
  /// it is queued, so the shared Mac can tell input held up by a stall from input sent now.
  public var sent: UInt64 = 0

  /// Creates a scroll.
  ///
  /// - Parameters:
  ///   - dx: Across, in hundredths.
  ///   - dy: Down, in hundredths.
  ///   - lines: Whether the deltas are lines.
  ///   - phase: The gesture's phase.
  ///   - momentum: The coasting's phase.
  public init(dx: Int32, dy: Int32, lines: Bool, phase: ScrollPhase, momentum: ScrollMomentum) {
    self.dx = dx
    self.dy = dy
    self.lines = lines
    self.phase = phase
    self.momentum = momentum
  }

  init(from reader: inout ByteReader) throws(WireError) {
    dx = try reader.s32()
    dy = try reader.s32()
    lines = try reader.flag()
    guard let phase = ScrollPhase(rawValue: try reader.u8()),
      let momentum = ScrollMomentum(rawValue: try reader.u8())
    else {
      throw .unknownValue
    }
    self.phase = phase
    self.momentum = momentum
    sent = try reader.u64()
  }

  func write(to writer: inout ByteWriter) {
    writer.s32(dx)
    writer.s32(dy)
    writer.flag(lines)
    writer.u8(phase.rawValue)
    writer.u8(momentum.rawValue)
    writer.u64(sent)
  }
}
