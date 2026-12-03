import CryptoKit
import Foundation
import Security

/// What pins another Mac: the SHA-256 of its public key, as X9.63 bytes.
public struct KeyHash: Hashable, Sendable, Codable {
  /// The 32 bytes.
  public let bytes: Data

  /// Creates the hash of a public key.
  ///
  /// Fails when the key can't be exported.
  ///
  /// - Parameter key: A P-256 public key.
  public init?(of key: SecKey) {
    guard let raw = SecKeyCopyExternalRepresentation(key, nil) as Data? else {
      return nil
    }
    bytes = Data(SHA256.hash(data: raw))
  }

  /// Creates the hash of a certificate's public key.
  ///
  /// Fails when the certificate has no key Security can read.
  ///
  /// - Parameter certificate: A certificate.
  public init?(of certificate: SecCertificate) {
    guard let key = SecCertificateCopyKey(certificate) else {
      return nil
    }
    self.init(of: key)
  }

  /// Creates a hash from stored bytes.
  ///
  /// - Parameter bytes: 32 bytes saved earlier.
  public init(bytes: Data) {
    self.bytes = bytes
  }
}
