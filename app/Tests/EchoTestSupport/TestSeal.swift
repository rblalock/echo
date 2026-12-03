import EchoLink
import Security

/// A seal over a fresh key that lives only in memory, for stores in tests.
public enum TestSeal {
  /// A new seal.
  public static func make() -> Seal {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil),
      let seal = Seal(privateKey: key, counter: .unsaved())
    else {
      fatalError("this Mac can't make a P-256 key")
    }
    return seal
  }
}
