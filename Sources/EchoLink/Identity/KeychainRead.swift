import Foundation

/// A ``KeychainLookup`` of one of Echo's items, with the bytes it found.
enum KeychainRead: Equatable {
  /// The item's bytes.
  case found(Data)
  /// There is no such item yet.
  case absent
  /// The Keychain couldn't say now, or the item held no bytes.
  case unreadable
}
