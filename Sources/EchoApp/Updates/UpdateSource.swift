import CoreServices
import CryptoKit
import Foundation

/// Where Echo's updates come from and who signs them: the feed's HTTPS address and Ed25519 key, and the developer's
/// team, all three named by the running copy's signed Info.plist.
nonisolated struct UpdateSource: Sendable {
  // An Ed25519 public key's length.
  private static let publicKeyBytes = 32
  // The signed feed is a few hundred bytes. A server sending more is cut off before it fills memory.
  private static let maximumFeedBytes: Int64 = 64 * 1024
  // Reads the image to hash it in a few large reads: it is about 4 MB.
  private static let readBlockBytes = 1024 * 1024
  // HTTP's OK: anything else, a redirect included, is refused.
  private static let okStatus = 200

  /// The signed feed.
  let feed: URL
  /// The key the feed is signed with.
  let key: Data
  /// The signature every copy of Echo from this source carries.
  let signer: CodeCheck

  /// The source the signed app names, or nil when it names none, or one that isn't safe to use.
  ///
  /// - Parameters:
  ///   - address: The feed's address: HTTPS, ending in `/updates/stable.json`, with no user, query or fragment.
  ///   - publicKey: The feed's Ed25519 key, in base64.
  ///   - team: The developer's team identifier.
  init?(address: String?, publicKey: String?, team: String?) {
    guard let address, let url = URL(string: address), let host = url.host, !host.isEmpty,
      url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
      url.path.hasSuffix("/updates/stable.json"), let publicKey, let key = Data(base64Encoded: publicKey),
      key.count == Self.publicKeyBytes, let signer = CodeCheck(team: team)
    else { return nil }
    #if DEBUG
      let local = url.scheme == "http" && host == "127.0.0.1"
    #else
      let local = false
    #endif
    guard url.scheme == "https" || local else { return nil }
    self.feed = url
    self.key = key
    self.signer = signer
  }

  /// Reads the feed and checks its signature.
  ///
  /// - Parameter transport: How the feed is fetched.
  /// - Returns: The release it announces.
  /// - Throws: ``UpdateFailure/network`` when it can't be read, ``UpdateFailure/invalid`` when it isn't signed by
  ///   ``key`` or isn't well formed.
  @concurrent func check(through transport: UpdateTransport) async throws(UpdateFailure) -> UpdateRelease {
    let data: Data
    do {
      let (body, response) = try await transport.fetch(feed, Self.maximumFeedBytes)
      guard Self.accepts(response, at: feed) else { throw UpdateFailure.network }
      data = body
    } catch { throw .network }
    return try UpdateRelease.verified(data, key: key)
  }

  /// Downloads `release`'s image, stopping one that brings more bytes than the feed signed.
  ///
  /// - Parameters:
  ///   - release: The release, as the feed signed it.
  ///   - transport: How the image is fetched.
  ///   - progress: Called with the share of it received, from 0 to 1, as it comes.
  /// - Returns: The image, not yet checked, which the caller owns.
  /// - Throws: ``UpdateFailure/network`` when it can't be downloaded.
  @concurrent func download(
    _ release: UpdateRelease,
    through transport: UpdateTransport,
    progress: @escaping @MainActor @Sendable (Double) -> Void
  ) async throws(UpdateFailure) -> URL {
    let url = image(of: release)
    let size = Int64(release.size)
    let (counts, report) = AsyncStream<Int64>.makeStream(bufferingPolicy: .bufferingNewest(1))
    async let downloaded = Self.download(url, limit: size, through: transport, reporting: report)
    for await count in counts {
      await progress(Double(count) / Double(max(size, 1)))
    }
    let file: URL
    let response: URLResponse
    do { (file, response) = try await downloaded } catch { throw .network }
    guard Self.accepts(response, at: url) else {
      try? FileManager.default.removeItem(at: file)
      throw .network
    }
    return file
  }

  /// Checks a downloaded image against the release the feed signed, its size and SHA-256, and marks it as downloaded
  /// from the feed's server, so Gatekeeper assesses it as a download.
  ///
  /// - Parameters:
  ///   - file: The image.
  ///   - release: The release, as the feed signed it.
  /// - Throws: ``UpdateFailure/invalid`` when it doesn't match, ``UpdateFailure/save`` when it can't be read or
  ///   marked.
  @concurrent func verify(image file: URL, as release: UpdateRelease) async throws(UpdateFailure) {
    guard try Self.digest(of: file, size: release.size) == release.sha256 else { throw .invalid }
    var marked = file
    var attributes = URLResourceValues()
    attributes.quarantineProperties = [
      kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload,
      kLSQuarantineDataURLKey as String: image(of: release),
    ]
    do { try marked.setResourceValues(attributes) } catch { throw .save }
  }

  /// Checks that the app at `app` is Echo, signed by its developer, and the release the feed signed, from this feed.
  ///
  /// - Parameters:
  ///   - app: The app bundle.
  ///   - release: The release the feed signed.
  /// - Throws: ``UpdateFailure/invalid`` when it isn't.
  @concurrent func verify(app: URL, as release: UpdateRelease) async throws(UpdateFailure) {
    try await signer.verify(app)
    let version = try AppVersion.read(at: app)
    guard version.matches(release, from: self) else {
      throw .invalid
    }
  }

  // Downloads `url`, reporting the bytes received until it ends.
  private static func download(
    _ url: URL,
    limit: Int64,
    through transport: UpdateTransport,
    reporting report: AsyncStream<Int64>.Continuation
  ) async throws -> (URL, URLResponse) {
    defer { report.finish() }
    return try await transport.download(url, limit) { report.yield($0) }
  }

  private func image(of release: UpdateRelease) -> URL {
    feed.deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: release.path)
  }

  // Only a direct answer from the address asked: redirects are refused, so a 3xx comes back as itself.
  private static func accepts(_ response: URLResponse, at url: URL) -> Bool {
    (response as? HTTPURLResponse)?.statusCode == okStatus && response.url == url
  }

  // The file's SHA-256, in lowercase hex, when it is exactly `size` bytes.
  private static func digest(of file: URL, size: Int) throws(UpdateFailure) -> String {
    let handle: FileHandle
    do { handle = try FileHandle(forReadingFrom: file) } catch { throw .save }
    defer { try? handle.close() }
    var digest = SHA256()
    var count = 0
    while true {
      let block: Data
      do { block = try handle.read(upToCount: readBlockBytes) ?? Data() } catch { throw .save }
      guard !block.isEmpty else { break }
      count += block.count
      guard count <= size else { throw .invalid }
      digest.update(data: block)
    }
    guard count == size else { throw .invalid }
    return Data(digest.finalize()).hex
  }
}
