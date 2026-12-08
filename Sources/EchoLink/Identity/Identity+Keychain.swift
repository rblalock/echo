import Foundation
import Security

extension Identity {
  private static let tag = Data("dev.theiskaa.echo.identity".utf8)

  /// This Mac's identity, from the key kept in the Keychain, made there the first time: in the data protection
  /// keychain when Echo is signed with its access group, else in the login keychain.
  ///
  /// The key never leaves the Keychain and only Echo, signed as it is, can use it. The first time the data protection
  /// keychain is there, a key in the login keychain isn't copied into it, since that would export the private key: a
  /// new key is made and the old one deleted, and Macs paired before must pair again.
  ///
  /// - Parameter name: The name the certificate carries.
  /// - Returns: The identity, and whether the key was made anew in place of one in the login keychain that had saved a
  ///   list of paired Macs.
  /// - Throws: ``LinkError/identityUnavailable`` when the Keychain can't give or keep the key.
  public static func keychain(name: String) throws(LinkError) -> (identity: Identity, moved: Bool) {
    try keychain(name: name, in: .available)
  }

  // The same, in a keychain chosen by the caller.
  static func keychain(name: String, in place: KeychainPlace) throws(LinkError) -> (identity: Identity, moved: Bool) {
    let stored = try storedKey(in: place)
    // A key in the login keychain that can't be read now doesn't stop the launch or count as moved: it is only ever
    // deleted, never used.
    let left = place == .dataProtection ? try? storedKey(in: .login) : nil
    guard let key = stored ?? newKey(in: place),
      let identity = Identity(privateKey: key, name: name, counter: .keychain(in: place))
    else {
      throw .identityUnavailable
    }
    // Asked only when the key moved, and before it is deleted: Macs were paired with the old key if it saved a list.
    let moved = stored == nil && left != nil && savedList(in: .login)
    // Every launch in the data protection keychain clears what the login keychain still holds, so an old key, list
    // or serial a failed delete left behind never stays under Echo's name.
    if place == .dataProtection {
      forgetLogin()
    }
    return (identity, moved)
  }

  // Whether a list of paired Macs was saved in `place`; a serial that can't be read counts, so the person hears why
  // Macs paired before no longer connect.
  private static func savedList(in place: KeychainPlace) -> Bool {
    let counter = SealCounter.keychain(in: place)
    return counter.read() != 0
  }

  private static func storedKey(in place: KeychainPlace) throws(LinkError) -> SecKey? {
    var query: [CFString: Any] = [
      kSecClass: kSecClassKey,
      kSecAttrApplicationTag: tag,
      kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
      kSecReturnRef: true,
    ]
    query.merge(place.query) { _, new in new }
    var item: CFTypeRef?
    // Unsafe: Security writes the found item through a pointer to `item`, which lives for the call.
    switch KeychainLookup(unsafe SecItemCopyMatching(query as CFDictionary, &item)) {
    case .found:
      guard let item, CFGetTypeID(item) == SecKeyGetTypeID() else {
        throw .identityUnavailable
      }
      // Safe: the type ID was just checked, and Core Foundation types can't be cast with `as?`.
      return unsafe unsafeDowncast(item, to: SecKey.self)
    case .absent:
      return nil
    case .unreadable:
      throw .identityUnavailable
    }
  }

  private static func newKey(in place: KeychainPlace) -> SecKey? {
    var keyAttributes: [CFString: Any] = [
      kSecAttrIsPermanent: true,
      kSecAttrApplicationTag: tag,
    ]
    if place == .dataProtection {
      keyAttributes[kSecAttrAccessControl] = SecAccessControlCreateWithFlags(nil, KeychainPlace.accessible, [], nil)
    }
    var attributes: [CFString: Any] = [
      kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits: 256,
      kSecAttrLabel: "Echo",
      kSecPrivateKeyAttrs: keyAttributes,
    ]
    attributes.merge(place.query) { _, new in new }
    var error: Unmanaged<CFError>?
    // Unsafe: Security writes the error through a pointer to `error`, which lives for the call.
    let key = unsafe SecKeyCreateRandomKey(attributes as CFDictionary, &error)
    if key == nil {
      // Unsafe: the error Security made is taken over once, here.
      let made = unsafe error?.takeRetainedValue()
      let reason = made?.localizedDescription ?? "unknown"
      Log.trust.error("This Mac's key couldn't be made: \(reason, privacy: .public)")
    }
    return key
  }

  // The login keychain's key, list and serial, once the data protection keychain holds new ones: left there, another
  // program could still use the old key's name.
  private static func forgetLogin() {
    // Named as the login keychain's, so it can never reach the new key of the same tag in the data protection one.
    let key: [CFString: Any] = [
      kSecClass: kSecClassKey,
      kSecAttrApplicationTag: tag,
      kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
      kSecUseDataProtectionKeychain: false,
    ]
    let status = SecItemDelete(key as CFDictionary)
    if status != errSecSuccess, status != errSecItemNotFound {
      Log.trust.error("The login keychain's old key wasn't deleted: \(status, privacy: .public)")
    }
    SealCounter.forget(in: .login)
    ListKeeping.forget(in: .login)
  }
}
