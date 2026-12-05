import Foundation
import Network

extension LinkHealth {
  // Network keeps the report itself, so it should come at once; this only bounds one that never comes, so a session
  // ending never waits on it. Such a read keeps the connection until Network answers, so none is started once the
  // connection has ended (`Link.health()`).
  private static let reportLimit = Duration.milliseconds(500)

  /// Reads a connection's health from Network's data transfer report, across all its paths.
  ///
  /// - Parameter connection: The connection.
  /// - Returns: The reading, or nil when Network gives none in time or the caller is cancelled.
  static func read(_ connection: NetworkConnection<QUIC>) async -> LinkHealth? {
    // A real report is read on the real clock: never in a unit test.
    let pause: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    return try? await withDeadline(reportLimit, failure: .closed, pause: pause) { () async throws(LinkError) in
      guard let path = try? await connection.dataTransferReport().aggregatePathReport else {
        throw .closed
      }
      return LinkHealth(
        smoothed: .seconds(path.transportSmoothedRTT),
        least: .seconds(path.transportMinimumRTT),
        variance: .seconds(path.transportRTTVariance),
        resent: path.retransmittedTransportByteCount
      )
    }
  }
}
