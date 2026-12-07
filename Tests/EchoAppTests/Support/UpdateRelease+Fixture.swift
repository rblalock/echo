import CryptoKit
import Foundation

@testable import EchoApp

extension UpdateRelease {
  /// Echo 1.2.0, build 2, for an image of `image`'s size and SHA-256 unless given others.
  static func fixture(image: Data = Data(), size: Int? = nil, sha256: String? = nil) -> Self {
    UpdateRelease(
      schema: 1,
      bundleID: "dev.theiskaa.echo",
      version: "1.2.0",
      build: 2,
      minimumMacOS: "26",
      architectures: ["arm64"],
      path: "releases/Echo-1.2.0.dmg",
      size: size ?? image.count,
      sha256: sha256 ?? Data(SHA256.hash(data: image)).hex,
      notes: "Echo for Mac."
    )
  }
}
