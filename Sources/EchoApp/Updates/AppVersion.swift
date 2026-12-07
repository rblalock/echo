import Foundation

/// The version an Echo app's Info.plist names, and the feed, key and team it updates from.
nonisolated struct AppVersion: Decodable {
  /// "1.2.0".
  let version: String
  /// The build, a whole number as text.
  let build: String
  /// The feed it checks, if it names one.
  let feed: String?
  /// The key that feed is signed with, in base64.
  let key: String?
  /// The developer's team its updates must be signed by.
  let team: String?

  private enum CodingKeys: String, CodingKey {
    case version = "CFBundleShortVersionString"
    case build = "CFBundleVersion"
    case feed = "EchoUpdateFeedURL"
    case key = "EchoUpdatePublicKey"
    case team = "EchoTeamIdentifier"
  }

  /// Reads the version of the app at `app`.
  ///
  /// - Parameter app: The app bundle.
  /// - Returns: Its version.
  /// - Throws: ``UpdateFailure/invalid`` when its Info.plist can't be read.
  static func read(at app: URL) throws(UpdateFailure) -> Self {
    do {
      let bytes = try Data(contentsOf: app.appending(path: "Contents/Info.plist"))
      return try PropertyListDecoder()
        .decode(Self.self, from: bytes)
    } catch { throw .invalid }
  }

  /// Whether an app with this version is the release the feed signed, updating from the same feed, key and team: a
  /// copy that named others would leave this one's updates behind.
  func matches(_ release: UpdateRelease, from source: UpdateSource) -> Bool {
    version == release.version && build == String(release.build) && feed == source.feed.absoluteString
      && key == source.key.base64EncodedString() && team == source.signer.team
  }
}
