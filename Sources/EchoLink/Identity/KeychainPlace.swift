import Foundation
import Security

/// Where Echo keeps this Mac's key, the paired list and its serial. The data protection keychain lets only apps signed
/// into Echo's keychain access group reach them, so no other program running as the person can delete or replace them;
/// macOS gives it only to an app whose provisioning profile grants that group. Without one, the login keychain, which
/// guards using the key but not deleting it or adding another under its name.
enum KeychainPlace: Equatable, Sendable {
  case dataProtection
  case login

  /// The data protection keychain when this app is signed with a keychain access group, else the login keychain.
  static let available = probe()

  /// What every query and new item here carries.
  var query: [CFString: Any] {
    switch self {
    case .dataProtection: [kSecUseDataProtectionKeychain: true]
    case .login: [kSecUseDataProtectionKeychain: false]
    }
  }

  /// How long a new item may be read: from the first unlock after the Mac starts, so a shared Mac whose screen is
  /// locked still answers, and never on another Mac, so a backup restored elsewhere doesn't carry this Mac's key.
  static var accessible: CFString {
    kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
  }

  // Read from Echo's own signature: an app without the access group can't add to the data protection keychain, but a
  // query there finds nothing rather than saying so, so asking the keychain can't tell.
  private static func probe() -> KeychainPlace {
    guard let task = SecTaskCreateFromSelf(nil),
      SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) != nil
    else {
      return .login
    }
    return .dataProtection
  }
}
