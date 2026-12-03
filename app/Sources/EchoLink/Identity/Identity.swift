import Foundation
import Network
import Security

/// This Mac as the other Mac sees it: a certificate around its P-256 key, and the key's hash the other Mac pins.
public struct Identity: @unchecked Sendable {
  /// The hash the other Mac pins.
  public let keyHash: KeyHash
  /// Signs and checks what only this Mac's Echo may write, such as the list of paired Macs.
  public let seal: Seal
  // Unchecked: SecIdentity and sec_identity_t are immutable Core Foundation objects, safe to share between
  // threads; they just aren't marked Sendable.
  let tls: sec_identity_t

  /// Wraps a key in its certificate; fails when the key can't make one.
  ///
  /// - Parameters:
  ///   - privateKey: This Mac's P-256 private key.
  ///   - name: The name the certificate carries.
  ///   - counter: Where the seal keeps its newest serial: the Keychain for the app, memory elsewhere.
  public init?(privateKey: SecKey, name: String, counter: SealCounter = .unsaved()) {
    guard let certificate = SelfSignedCertificate.make(privateKey: privateKey, name: name),
      let hash = KeyHash(of: certificate),
      let identity = SecIdentityCreate(nil, certificate, privateKey),
      let tls = sec_identity_create(identity),
      let seal = Seal(privateKey: privateKey, counter: counter)
    else {
      return nil
    }
    keyHash = hash
    self.seal = seal
    self.tls = tls
  }
}
