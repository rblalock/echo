import Foundation
import Testing

@testable import EchoApp

struct AppVersionTests {
  @Test("a staged copy is the signed release only with its version, build, feed and key")
  func matches() throws {
    let source = try UpdateSource.fixture()
    let feed = source.feed.absoluteString
    let key = source.key.base64EncodedString()
    let release = UpdateRelease.fixture()
    let exact = AppVersion(version: "1.2.0", build: "2", feed: feed, key: key)
    #expect(exact.matches(release, from: source))
    let others = [
      AppVersion(version: "1.2.1", build: "2", feed: feed, key: key),
      AppVersion(version: "1.2.0", build: "3", feed: feed, key: key),
      AppVersion(version: "1.2.0", build: "2", feed: "https://example.com/updates/stable.json", key: key),
      AppVersion(version: "1.2.0", build: "2", feed: feed, key: nil),
    ]
    for other in others {
      #expect(!other.matches(release, from: source))
    }
  }
}
