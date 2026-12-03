import Foundation
import Security
import Testing

@testable import EchoLink

struct SelfSignedCertificateTests {
  private static func key() throws -> SecKey {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    return try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
  }

  @Test("the certificate parses, carries the key that signed it, and verifies with that key")
  func parses() throws {
    let key = try Self.key()
    let certificate = try #require(SelfSignedCertificate.make(privateKey: key, name: "Echo"))
    let publicKey = try #require(SecKeyCopyPublicKey(key))
    #expect(KeyHash(of: certificate) == KeyHash(of: publicKey))
    #expect(SecCertificateCopySubjectSummary(certificate) as String? == "Echo")
    var trust: SecTrust?
    SecTrustCreateWithCertificates(certificate, SecPolicyCreateBasicX509(), &trust)
    let anchored = try #require(trust)
    SecTrustSetAnchorCertificates(anchored, [certificate] as CFArray)
    #expect(SecTrustEvaluateWithError(anchored, nil))
  }

  @Test("a key and its certificate make a TLS identity without touching the Keychain")
  func identity() throws {
    let key = try Self.key()
    let certificate = try #require(SelfSignedCertificate.make(privateKey: key, name: "Echo"))
    #expect(SecIdentityCreate(nil, certificate, key) != nil)
  }

  @Test("integers with the top bit set get a leading zero, so they stay positive")
  func positiveIntegers() {
    #expect(DER.integer(Data([0x80, 0x01])) == Data([0x02, 0x03, 0x00, 0x80, 0x01]))
    #expect(DER.integer(Data([0x00, 0x00, 0x7F])) == Data([0x02, 0x01, 0x7F]))
  }

  @Test("lengths of 128 bytes and more use the long form")
  func longLength() {
    let content = Data(count: 300)
    let element = DER.element(0x04, content)
    #expect(element.prefix(4) == Data([0x04, 0x82, 0x01, 0x2C]))
  }
}
