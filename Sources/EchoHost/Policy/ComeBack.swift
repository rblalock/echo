/// How long after a session ends its viewer may still come back on a new link: its two minutes of tries, plus the five
/// seconds of silence after which it gives a link up, as this Mac may see the session end that much sooner than the
/// viewer starts trying. What is held for it is kept that long, and an update waits that long.
enum ComeBack {
  /// The time.
  static let within = Duration.seconds(125)
}
