import Synchronization

/// What is kept of connections the other Mac ended, never let go while Echo runs. On macOS 26.2 Network traps when the
/// last copy of a QUIC stream goes once the other side has ended its connection, whether it said goodbye, quit,
/// crashed or dropped off the network: seen four times on 2026-12-03, a viewer letting go of its link seconds after the
/// shared Mac quit, before Network had even said the connection was over. Each costs a few small objects; a connection
/// this Mac ends itself is let go as usual, and its going ends it, which has never trapped.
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
