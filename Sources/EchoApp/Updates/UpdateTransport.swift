import Foundation

/// How the updater reaches its feed and image: over HTTPS, never following a redirect, each kind of request within its
/// own time. The tests hand in their own.
nonisolated struct UpdateTransport: Sendable {
  /// Fetches a small document, stopping one longer than `limit` bytes.
  let fetch: @Sendable (_ url: URL, _ limit: Int64) async throws -> (Data, URLResponse)
  /// Downloads a file to a temporary location, reporting the bytes received so far, and stops once more than `limit`
  /// bytes came. The caller owns the file.
  let download:
    @Sendable (_ url: URL, _ limit: Int64, _ received: @escaping @Sendable (Int64) -> Void) async throws -> (
      URL, URLResponse
    )

  // The feed is a few hundred bytes: half a minute covers a slow link, and a quiet check that can't reach it ends.
  private static let feedLimit: TimeInterval = 30
  // The image is about 4 MB: ten minutes still finishes it on a link of 60 kilobits a second.
  private static let imageLimit: TimeInterval = 600

  /// The network, through one session for the feed and one for the image, each made once.
  static func live() -> Self {
    let feeds = session(limit: feedLimit)
    let images = session(limit: imageLimit)
    return Self(
      fetch: { url, limit in
        try await feeds.data(from: url, delegate: TaskWatch(limit: limit))
      },
      download: { url, limit, received in
        try await images.download(from: url, delegate: TaskWatch(limit: limit, received: received))
      }
    )
  }

  private static func session(limit: TimeInterval) -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForResource = limit
    return URLSession(configuration: configuration)
  }
}
