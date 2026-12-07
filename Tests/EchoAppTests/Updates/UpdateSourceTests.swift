import Foundation
import Testing

@testable import EchoApp

struct UpdateSourceTests {
  private let image = Data("an image".utf8)

  private func downloaded(
    _ release: UpdateRelease,
    status: Int = 200,
    from server: URL? = nil
  ) async throws -> URL {
    let source = try UpdateSource.fixture()
    let file = try await source.download(release, through: .serving(image, status: status, from: server)) { _ in }
    try await source.verify(image: file, as: release)
    return file
  }

  @Test("an image of the size and hash the feed signed is kept, and marked as downloaded")
  func matching() async throws {
    let file = try await downloaded(UpdateRelease.fixture(image: image))
    defer { try? FileManager.default.removeItem(at: file) }
    let values = try file.resourceValues(forKeys: [.quarantinePropertiesKey])
    #expect(values.quarantineProperties != nil)
  }

  @Test("an image of another size or hash than the feed signed is refused")
  func mismatched() async throws {
    await #expect(throws: UpdateFailure.invalid) {
      try await downloaded(UpdateRelease.fixture(image: image, size: image.count + 1))
    }
    await #expect(throws: UpdateFailure.invalid) {
      try await downloaded(UpdateRelease.fixture(image: image, sha256: String(repeating: "0", count: 64)))
    }
  }

  @Test("an image the server didn't send as asked is refused before it is checked")
  func notOK() async throws {
    await #expect(throws: UpdateFailure.network) {
      try await downloaded(UpdateRelease.fixture(image: image), status: 302)
    }
  }

  @Test("an image answered from another address than the one asked is refused")
  func otherAddress() async throws {
    let elsewhere = try #require(URL(string: "https://example.net/releases/Echo-1.2.0.dmg"))
    await #expect(throws: UpdateFailure.network) {
      try await downloaded(UpdateRelease.fixture(image: image), from: elsewhere)
    }
  }

  @Test("a feed address must be HTTPS, with a full public key and a developer team")
  func address() {
    let key = Data(repeating: 1, count: 32)
      .base64EncodedString()
    let feed = "https://example.org/updates/stable.json"
    #expect(UpdateSource(address: feed, publicKey: key, team: "A474HM679A") != nil)
    #expect(UpdateSource(address: "http://example.org/updates/stable.json", publicKey: key, team: "A474HM679A") == nil)
    #expect(UpdateSource(address: feed + "?x=1", publicKey: key, team: "A474HM679A") == nil)
    #expect(UpdateSource(address: feed, publicKey: "", team: "A474HM679A") == nil)
    #expect(UpdateSource(address: feed, publicKey: key, team: nil) == nil)
  }
}
