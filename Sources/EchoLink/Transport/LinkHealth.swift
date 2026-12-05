/// What QUIC believes of a connection's path, from Network's own report: the round trip, smoothed and least, how much
/// it swings, and the bytes it sent again. A few seconds of queueing on a busy radio leave these inflated long after
/// the path is clear, which no setting of the connection resets.
public struct LinkHealth: Equatable, Sendable {
  /// The smoothed round trip.
  public let smoothed: Duration
  /// The least round trip seen.
  public let least: Duration
  /// How much the round trip swings.
  public let variance: Duration
  /// Bytes sent again, over the span Network's report covers.
  public let resent: UInt64

  /// Makes a reading.
  ///
  /// - Parameters:
  ///   - smoothed: The smoothed round trip.
  ///   - least: The least round trip seen.
  ///   - variance: How much the round trip swings.
  ///   - resent: Bytes sent again, over the span Network's report covers.
  public init(smoothed: Duration, least: Duration, variance: Duration, resent: UInt64) {
    self.smoothed = smoothed
    self.least = least
    self.variance = variance
    self.resent = resent
  }

  /// How long QUIC waits for an acknowledgement before it probes, before any doubling: the smoothed round trip and
  /// four times its swing (RFC 9002; the peer's acknowledgement delay, which Network doesn't report, is left out). A
  /// stuck connection on a 4 ms path carried 1.7–5.1 s.
  public var probeTimeout: Duration {
    smoothed + variance * 4
  }

  /// The reading as the log shows it.
  public var logLine: String {
    let resentKB = resent / 1_000
    return
      "round trip \(Self.ms(smoothed)) (least \(Self.ms(least)), swing \(Self.ms(variance))), probe timeout "
      + "\(Self.ms(probeTimeout)), \(resentKB) KB sent again"
  }

  private static func ms(_ duration: Duration) -> String {
    "\(Int((duration / .milliseconds(1)).rounded())) ms"
  }
}
