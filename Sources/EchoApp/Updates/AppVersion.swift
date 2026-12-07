import Foundation

/// The version an Echo app's Info.plist names, and the feed it checks for its own updates.
nonisolated struct AppVersion: Decodable {
  /// "1.2.0".
  let version: String
  /// The build, a whole number as text.
  let build: String
  /// The feed it checks, if it names one.
  let feed: String?
  /// The key that feed is signed with, in base64.
  let key: String?

  private enum CodingKeys: String, CodingKey {
    case version = "CFBundleShortVersionString"
    case build = "CFBundleVersion"
    case feed = "EchoUpdateFeedURL"
    case key = "EchoUpdatePublicKey"
  }

  /// Reads the version of the app at `app`.
  ///
  /// - Throws: ``UpdateFailure/invalid`` when its Info.plist can't be read.
  init(at app: URL) throws(UpdateFailure) {
    do {
      let bytes = try Data(contentsOf: app.appending(path: "Contents/Info.plist"))
      self = try PropertyListDecoder()
        .decode(Self.self, from: bytes)
    } catch { throw .invalid }
  }

  /// A version as given, for tests of the rule below.
  init(version: String, build: String, feed: String?, key: String?) {
    self.version = version
    self.build = build
    self.feed = feed
    self.key = key
  }

  /// Whether an app with this version is the release the feed signed, from the same feed and key: a copy that
  /// checked a different feed would leave this one's updates behind.
  func matches(_ release: UpdateRelease, from source: UpdateSource) -> Bool {
    version == release.version && build == String(release.build) && feed == source.feed.absoluteString
      && key == source.key.base64EncodedString()
  }
}
