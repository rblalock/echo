import Foundation
import Security

extension SealCounter {
  private static let service = "dev.theiskaa.echo.paired-serial"

  /// The counter kept in the Keychain beside this Mac's key, which only Echo, signed as it is, may change.
  ///
  /// - Parameter place: The keychain the key is in.
  /// - Returns: The counter.
  static func keychain(in place: KeychainPlace) -> SealCounter {
    SealCounter(read: { stored(in: place) }, write: { store($0, in: place) })
  }

  /// Deletes the counter, once a new key in another keychain has taken over.
  ///
  /// - Parameter place: The keychain it is in.
  static func forget(in place: KeychainPlace) {
    let status = SecItemDelete(query(in: place) as CFDictionary)
    if status != errSecSuccess, status != errSecItemNotFound {
      Log.trust.error("The paired list's old serial wasn't deleted: \(status, privacy: .public)")
    }
  }

  private static func query(in place: KeychainPlace) -> [CFString: Any] {
    var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
    query.merge(place.query) { _, new in new }
    return query
  }

  /// The serial a lookup gives: zero only when there is no item yet; nil, unknown, for any failure or for bytes that
  /// aren't a serial, so a failure can't reset it.
  ///
  /// - Parameters:
  ///   - lookup: What the Keychain answered.
  ///   - data: The item's bytes, when found.
  /// - Returns: The serial, or nil when unknown.
  static func serial(_ lookup: KeychainLookup, _ data: Data?) -> UInt64? {
    switch lookup {
    case .absent:
      return 0
    case .unreadable:
      return nil
    case .found:
      guard let data, data.count == MemoryLayout<UInt64>.size else {
        return nil
      }
      return data.reduce(0) { $0 << 8 | UInt64($1) }
    }
  }

  private static func stored(in place: KeychainPlace) -> UInt64? {
    var query = query(in: place)
    query[kSecReturnData] = true
    var item: CFTypeRef?
    // Unsafe: Security writes the found item through a pointer to `item`, which lives for the call.
    let status = unsafe SecItemCopyMatching(query as CFDictionary, &item)
    guard let serial = Self.serial(KeychainLookup(status), item as? Data) else {
      Log.trust.error("The paired list's serial couldn't be read: \(status, privacy: .public)")
      return nil
    }
    return serial
  }

  private static func store(_ serial: UInt64, in place: KeychainPlace) {
    let data = serial.bigEndianBytes
    let query = query(in: place)
    var status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
    if status == errSecItemNotFound {
      var adding = query
      adding[kSecValueData] = data
      adding[kSecAttrLabel] = "Echo"
      if place == .dataProtection {
        adding[kSecAttrAccessible] = KeychainPlace.accessible
      }
      status = SecItemAdd(adding as CFDictionary, nil)
    }
    // The list is saved either way; without the serial kept, only an older copy put back goes unnoticed.
    if status != errSecSuccess {
      Log.trust.error("The paired list's serial wasn't kept in the Keychain: \(status, privacy: .public)")
    }
  }
}
