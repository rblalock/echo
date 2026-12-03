import Foundation
import Security

/// The certificate each Mac presents: X.509 v3, self-signed with its P-256 key. It is only a container for the key,
/// since the other Mac trusts the key's hash and nothing in the certificate, so its fields are fixed.
///
/// Apple has no API that makes a certificate; this one shape is about a page of DER, against a package with three
/// dependencies.
enum SelfSignedCertificate {
  private static let ecdsaWithSHA256: [UInt64] = [1, 2, 840, 10_045, 4, 3, 2]
  private static let ecPublicKey: [UInt64] = [1, 2, 840, 10_045, 2, 1]
  private static let prime256v1: [UInt64] = [1, 2, 840, 10_045, 3, 1, 7]
  private static let commonName: [UInt64] = [2, 5, 4, 3]
  // RFC 5280: dates through 2049 are UTCTime; 99991231235959Z means no expiry.
  private static let notBefore = "250101000000Z"
  private static let notAfter = "99991231235959Z"

  /// Makes and signs the certificate.
  ///
  /// - Parameters:
  ///   - privateKey: The Mac's P-256 private key, which signs it.
  ///   - name: The subject's common name.
  /// - Returns: The certificate, or nil when the key can't sign or Security refuses the result.
  static func make(privateKey: SecKey, name: String) -> SecCertificate? {
    guard let publicKey = SecKeyCopyPublicKey(privateKey),
      let point = SecKeyCopyExternalRepresentation(publicKey, nil) as Data?,
      let hash = KeyHash(of: publicKey)
    else {
      return nil
    }
    let algorithm = DER.sequence(DER.objectIdentifier(ecdsaWithSHA256))
    let subject = DER.sequence(DER.set(DER.sequence(DER.objectIdentifier(commonName), DER.utf8String(name))))
    let body = DER.sequence(
      DER.explicit(0, DER.integer(Data([2]))),
      DER.integer(serial(hash)),
      algorithm,
      subject,
      DER.sequence(DER.utcTime(notBefore), DER.generalizedTime(notAfter)),
      subject,
      DER.sequence(
        DER.sequence(DER.objectIdentifier(ecPublicKey), DER.objectIdentifier(prime256v1)),
        DER.bitString(point)
      )
    )
    guard
      let signature = SecKeyCreateSignature(privateKey, .ecdsaSignatureMessageX962SHA256, body as CFData, nil)
        as Data?
    else {
      return nil
    }
    return SecCertificateCreateWithData(nil, DER.sequence(body, algorithm, DER.bitString(signature)) as CFData)
  }

  // The key's hash, cut to 16 bytes with the top bit clear, so the serial is positive and stable for a key.
  private static func serial(_ hash: KeyHash) -> Data {
    var bytes = hash.bytes.prefix(16)
    bytes[bytes.startIndex] &= 0x7F
    return Data(bytes)
  }
}
