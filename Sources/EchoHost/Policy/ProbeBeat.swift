/// How often this Mac sends its clock probes, and which of them time the picture. The side pace reads the least of its
/// last four round trips, tuned on the viewer's probe every 50 ms, so this Mac sends one as often to pace what it
/// sends. The picture's pacing was tuned on a probe every 250 ms (``RoundTrip`` and ``LinkEstimate`` count four and
/// twenty in a row as a second and five seconds), so it hears every fifth.
enum ProbeBeat {
  /// The time between two probes.
  static let interval = Duration.milliseconds(50)
  // One probe in this many times the picture: 250 ms apart.
  private static let pictureEvery: UInt32 = 5

  /// Whether the probe of this number times the picture too.
  ///
  /// - Parameter id: The probe's number, counted up from 1.
  /// - Returns: Whether the picture hears it.
  static func timesPicture(_ id: UInt32) -> Bool {
    id % pictureEvery == 0
  }
}
