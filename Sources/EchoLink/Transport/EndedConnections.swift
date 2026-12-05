import Synchronization

/// What is kept of connections the other Mac ended, never let go while Echo runs. On macOS 26.2 Network traps when the
/// last copy of a QUIC stream goes once the other side has ended its connection, whether it said goodbye, quit,
/// crashed, dropped off the network or only probed: seen on 2026-12-03 on a viewer letting go of its link after the
/// shared Mac quit, and on a shared Mac letting go of a probe's streams. A viewer keeps a link the other Mac ended and
/// lets go of one it ended itself, which has never trapped; a shared Mac can't tell the two apart, so it keeps every
/// stream it is given. Each costs a few small objects.
package enum EndedConnections {
  private static let kept = Mutex<[any Sendable]>([])

  /// Keeps what holds an ended connection's streams for as long as Echo runs.
  ///
  /// - Parameter parts: A link, or what holds its streams.
  package static func keep(_ parts: any Sendable) {
    kept.withLock { $0.append(parts) }
  }

  /// How many are kept.
  package static var count: Int {
    kept.withLock { $0.count }
  }
}
