/// What happened, drawn as a small disc on the corner of the Mac: a symbol, grey for an ending, orange for a wait,
/// green for a Mac that can be opened.
public struct ViewerBadge: Equatable, Sendable {
  /// The badge's colour, by what the person can expect next.
  public enum Tone: Equatable, Sendable {
    /// Grey: it ended and nothing is pending.
    case ended
    /// Orange: waiting on someone, or take care.
    case waiting
    /// Green: it can be opened now.
    case ready
  }

  /// The SF Symbol drawn in the badge.
  public var symbol: String
  /// Grey or orange.
  public var tone: Tone

  /// Creates the badge.
  public init(symbol: String, tone: Tone) {
    self.symbol = symbol
    self.tone = tone
  }
}
