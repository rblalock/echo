import CryptoKit
import EchoWire
import Foundation

/// The six digits both Macs show while pairing. They come from both keys and both random values, and the viewer
/// commits to its value before seeing the shared Mac's, so nobody in the middle can make two connections show the
/// same code.
public struct PairingCode: Equatable, Sendable {
  private static let label = Data("echo pairing v1".utf8)
  private static let codes: UInt32 = 1_000_000

  /// The code as six digits, leading zeros kept.
  public let digits: String

  /// Derives the code.
  ///
  /// - Parameters:
  ///   - host: The shared Mac's key hash.
  ///   - viewer: The viewer's key hash.
  ///   - hostValue: The shared Mac's random value.
  ///   - viewerValue: The viewer's random value.
  public init(host: KeyHash, viewer: KeyHash, hostValue: PairingBytes, viewerValue: PairingBytes) {
    let digest = SHA256.hash(data: Self.label + host.bytes + viewer.bytes + hostValue.data + viewerValue.data)
    let number = digest.prefix(4)
      .reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
    let code = String(number % Self.codes)
    digits = String(repeating: "0", count: 6 - code.count) + code
  }

  /// What the viewer sends first: the SHA-256 of its value.
  ///
  /// - Parameter value: The viewer's random value.
  /// - Returns: The commitment.
  public static func commitment(to value: PairingBytes) -> PairingBytes {
    let digest = Array(SHA256.hash(data: value.data))
    return PairingBytes(InlineArray { digest[$0] })
  }

  /// Whether a revealed value is the one the viewer committed to.
  ///
  /// - Parameters:
  ///   - value: The revealed value.
  ///   - commitment: The commitment received earlier.
  /// - Returns: Whether they match.
  public static func reveals(_ value: PairingBytes, _ commitment: PairingBytes) -> Bool {
    Self.commitment(to: value) == commitment
  }
}
