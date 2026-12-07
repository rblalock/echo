import Foundation
import Testing

@testable import EchoApp

struct AppVersionTests {
  @Test("a staged copy is the signed release only with its version, build, feed, key and team")
  func matches() throws {
    let source = try UpdateSource.fixture()
    let feed = source.feed.absoluteString
    let key = source.key.base64EncodedString()
    let team = source.signer.team
    let release = UpdateRelease.fixture()
    let exact = AppVersion(version: "1.2.0", build: "2", feed: feed, key: key, team: team)
    #expect(exact.matches(release, from: source))
    let others = [
      AppVersion(version: "1.2.1", build: "2", feed: feed, key: key, team: team),
      AppVersion(version: "1.2.0", build: "3", feed: feed, key: key, team: team),
      AppVersion(version: "1.2.0", build: "2", feed: "https://example.com/updates/stable.json", key: key, team: team),
      AppVersion(version: "1.2.0", build: "2", feed: feed, key: nil, team: team),
      AppVersion(version: "1.2.0", build: "2", feed: feed, key: key, team: "B585IN780B"),
    ]
    for other in others {
      #expect(!other.matches(release, from: source))
    }
  }
}
