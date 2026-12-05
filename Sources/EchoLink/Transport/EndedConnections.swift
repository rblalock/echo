import Synchronization

/// What is kept of connections and streams, never let go while Echo runs. On macOS 26.2 a QUIC stream's last copy
/// going cancels it, and the cancel reads the stream's own metadata, which traps once the stream itself is no longer
/// connected, whatever its connection's state: when the other side ended its connection (it said goodbye, quit,
/// crashed, dropped off the network or only probed: seen on 2026-12-03 on a viewer letting go of its link after the
/// shared Mac quit, and on a shared Mac letting go of a probe's streams), and when it reset one stream of a live
/// connection (a viewer leaving mid-drop, 2026-12-05). A viewer keeps a link the other Mac ended and lets go of one it
/// ended itself, which has never trapped; a shared Mac can't tell any of this apart, so it keeps every stream it is
/// given, lanes and side streams alike. A kept side stream costs about 15 KB (10,000 kept on loopback, macOS 27).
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
