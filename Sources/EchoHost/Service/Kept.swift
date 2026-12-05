/// A running picture kept for a viewer's next session, encoding nothing meanwhile.
struct Kept: Sendable {
  /// Stops it, as no session takes it.
  let finish: @Sendable () async -> Void
  /// The same running picture for the session that takes it, with streams of its own.
  let handOver: @Sendable () -> Capturing
}
