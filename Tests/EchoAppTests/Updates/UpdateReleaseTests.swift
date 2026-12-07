import CryptoKit
import Foundation
import Testing

@testable import EchoApp

struct UpdateReleaseTests {
  private let key = Curve25519.Signing.PrivateKey()
  private let system = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)

  private func envelope(_ changes: [String: Any] = [:], signedBy signer: Curve25519.Signing.PrivateKey? = nil) throws
    -> Data
  {
    let fields: [String: Any] = [
      "schema": 1, "bundleID": "dev.theiskaa.echo", "version": "0.1.0", "build": 79, "minimumMacOS": "26",
      "architectures": ["arm64"], "path": "releases/Echo-0.1.0.dmg", "size": 3,
      "sha256": String(repeating: "f", count: 64), "notes": "Echo for Mac.",
    ]
    let payload = try JSONSerialization.data(withJSONObject: fields.merging(changes) { _, value in value })
    let signingKey = signer ?? key
    let signature = try signingKey.signature(for: payload)
    return try JSONEncoder()
      .encode(["payload": payload, "signature": signature])
  }

  @Test("only the pinned key can announce an update")
  func signingKey() throws {
    let forged = try envelope(signedBy: .init())
    #expect(throws: UpdateFailure.invalid) {
      try UpdateRelease.verified(forged, key: key.publicKey.rawRepresentation)
    }
  }

  @Test("a signed update must name Echo and its versioned disk image")
  func signedIdentityAndPath() throws {
    for change in [["bundleID": "another.app"], ["path": "../other.dmg"]] {
      let data = try envelope(change)
      #expect(throws: UpdateFailure.invalid) {
        try UpdateRelease.verified(data, key: key.publicKey.rawRepresentation)
      }
    }
  }

  @Test("a signed build is offered only to an older build on a supported Mac")
  func buildAndPlatform() throws {
    let release = try UpdateRelease.verified(envelope(), key: key.publicKey.rawRepresentation)
    #expect(try release.available(after: 78, on: system))
    #expect(try !release.available(after: 79, on: system))
    #expect(try !release.available(after: 80, on: system))
    for change: [String: Any] in [["architectures": ["x86_64"]], ["minimumMacOS": "26.0.1"]] {
      let other = try UpdateRelease.verified(envelope(change), key: key.publicKey.rawRepresentation)
      #expect(throws: UpdateFailure.incompatible) { try other.available(after: 78, on: system) }
    }
  }
}
