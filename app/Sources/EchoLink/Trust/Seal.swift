import Foundation
import Security

/// Signs the saved list of paired Macs with this Mac's private key, and checks it when read, so a program that edits,
/// replaces or puts back the file can't add a Mac to it and inherit Echo's leave to record and control the screen.
/// The key stays in the Keychain, where only Echo may use it. In the login keychain a program running as the person
/// could still delete it or add another under its name; the data protection keychain, used when Echo is signed with
/// its access group, stops that too (``KeychainPlace``).
public struct Seal: @unchecked Sendable {
  private static let algorithm = SecKeyAlgorithm.ecdsaSignatureMessageX962SHA256

  // Unchecked: SecKey is an immutable Core Foundation object, safe to share between threads.
  private let privateKey: SecKey
  private let publicKey: SecKey
  private let counter: SealCounter

  /// Creates a seal from this Mac's key; fails when the key has no public half.
  ///
  /// - Parameters:
  ///   - privateKey: This Mac's P-256 private key.
  ///   - counter: Where the newest serial is kept.
  public init?(privateKey: SecKey, counter: SealCounter) {
    guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
      return nil
    }
    self.privateKey = privateKey
    self.publicKey = publicKey
    self.counter = counter
  }

  /// The newest serial a list was saved under, or nil when it can't be read now.
  var latest: UInt64? {
    counter.read()
  }

  /// Records `serial` as the newest.
  ///
  /// - Parameter serial: The serial, newer than the one recorded.
  func record(_ serial: UInt64) {
    counter.write(serial)
  }

  /// The signature of `data`, or nil when the key can't sign.
  ///
  /// - Parameter data: The bytes.
  /// - Returns: The signature.
  func sign(_ data: Data) -> Data? {
    SecKeyCreateSignature(privateKey, Self.algorithm, data as CFData, nil) as Data?
  }

  /// Whether `signature` is this Mac's signature of `data`.
  ///
  /// - Parameters:
  ///   - signature: The signature.
  ///   - data: The bytes.
  /// - Returns: Whether it verifies.
  func verifies(_ signature: Data, of data: Data) -> Bool {
    SecKeyVerifySignature(publicKey, Self.algorithm, data as CFData, signature as CFData, nil)
  }
}
