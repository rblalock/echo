import CryptoKit
import Foundation

/// A release the feed announces, as its developer signed it: the version and build, the Macs it runs on, and its
/// image's path, size and SHA-256.
nonisolated struct UpdateRelease: Decodable, Equatable, Sendable {
  private static let versionFields = 3
  private static let digestLength = 64

  let schema: Int
  let bundleID: String
  let version: String
  let build: Int
  let minimumMacOS: String
  let architectures: [String]
  let path: String
  let size: Int
  let sha256: String
  let notes: String

  private struct Envelope: Decodable {
    let payload: Data
    let signature: Data
  }

  /// The release in a signed feed, once its Ed25519 signature checks out with `key` and every field is well formed.
  ///
  /// - Throws: ``UpdateFailure/invalid`` when it doesn't.
  static func verified(_ data: Data, key: Data) throws(UpdateFailure) -> Self {
    do {
      let envelope = try JSONDecoder()
        .decode(Envelope.self, from: data)
      let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
      guard publicKey.isValidSignature(envelope.signature, for: envelope.payload) else {
        throw UpdateFailure.invalid
      }
      let release = try JSONDecoder()
        .decode(Self.self, from: envelope.payload)
      guard release.schema == 1, release.bundleID == Configuration.bundleID, release.build > 0,
        validVersion(release.version, components: Self.versionFields...Self.versionFields),
        release.path == "releases/Echo-\(release.version).dmg",
        validVersion(release.minimumMacOS, components: 1...Self.versionFields),
        release.size > 0, release.sha256.count == Self.digestLength,
        release.sha256.allSatisfy({ $0.isASCII && $0.isHexDigit && !$0.isUppercase }),
        !release.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { throw UpdateFailure.invalid }
      return release
    } catch {
      throw .invalid
    }
  }

  private static func validVersion(_ text: String, components: ClosedRange<Int>) -> Bool {
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    return components.contains(parts.count)
      && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
  }

  /// Whether this release is newer than the installed build.
  ///
  /// - Throws: ``UpdateFailure/incompatible`` when it is, but can't run on this Mac.
  func available(after installed: Int, on system: OperatingSystemVersion) throws(UpdateFailure) -> Bool {
    guard build > installed else { return false }
    let current = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
    let parts = minimumMacOS.split(separator: ".")
      .map(String.init)
    let minimum = (parts + Array(repeating: "0", count: Self.versionFields - parts.count))
      .joined(separator: ".")
    guard architectures.contains("arm64"), current.compare(minimum, options: .numeric) != .orderedAscending else {
      throw .incompatible
    }
    return true
  }
}
