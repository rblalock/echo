import Security

/// What a Keychain lookup answered. Only "nothing there" means there is none: any other failure (a locked keychain, a
/// missing entitlement, a busy daemon) is unknown, so nothing is made or reset on it.
enum KeychainLookup: Equatable {
  /// The item is there.
  case found
  /// There is no such item yet.
  case absent
  /// The Keychain couldn't say now.
  case unreadable

  /// The meaning of a status from `SecItemCopyMatching`.
  ///
  /// - Parameter status: The status.
  init(_ status: OSStatus) {
    switch status {
    case errSecSuccess: self = .found
    case errSecItemNotFound: self = .absent
    default: self = .unreadable
    }
  }
}
