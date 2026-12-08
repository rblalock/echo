import Foundation
import Security

/// One of Echo's own Keychain items: a generic password named by its service, in the keychain this Mac's key is in.
struct KeychainItem: Sendable {
  private let service: String
  private let place: KeychainPlace

  /// Names the item.
  ///
  /// - Parameters:
  ///   - service: Its service name.
  ///   - place: The keychain it is in.
  init(service: String, in place: KeychainPlace) {
    self.service = service
    self.place = place
  }

  /// What the item holds now.
  ///
  /// - Returns: Its bytes, that there is none, or that the Keychain couldn't say.
  func read() -> KeychainRead {
    var query = query
    query[kSecReturnData] = true
    var item: CFTypeRef?
    // Unsafe: Security writes the found item through a pointer to `item`, which lives for the call.
    let status = unsafe SecItemCopyMatching(query as CFDictionary, &item)
    let lookup = KeychainLookup(status)
    if lookup == .absent {
      return .absent
    }
    if lookup == .found, let data = item as? Data {
      return .found(data)
    }
    Log.trust.error("Keychain item \(service, privacy: .public) couldn't be read: \(status, privacy: .public)")
    return .unreadable
  }

  /// Keeps `data` in the item in place of what it held, making the item the first time.
  ///
  /// - Parameter data: The bytes.
  /// - Returns: Whether the Keychain kept them.
  @discardableResult
  func write(_ data: Data) -> Bool {
    let change = [kSecValueData: data] as CFDictionary
    var status = SecItemUpdate(query as CFDictionary, change)
    if status == errSecItemNotFound {
      var adding = query
      adding[kSecValueData] = data
      adding[kSecAttrLabel] = "Echo"
      if place == .dataProtection {
        adding[kSecAttrAccessible] = KeychainPlace.accessible
      }
      status = SecItemAdd(adding as CFDictionary, nil)
      // Another copy of Echo made it in between.
      if status == errSecDuplicateItem {
        status = SecItemUpdate(query as CFDictionary, change)
      }
    }
    guard status == errSecSuccess else {
      Log.trust.error("Keychain item \(service, privacy: .public) wasn't kept: \(status, privacy: .public)")
      return false
    }
    return true
  }

  /// Deletes the item; one that isn't there is left as it is.
  func delete() {
    let status = SecItemDelete(query as CFDictionary)
    if status != errSecSuccess, status != errSecItemNotFound {
      Log.trust.error("Keychain item \(service, privacy: .public) wasn't deleted: \(status, privacy: .public)")
    }
  }

  private var query: [CFString: Any] {
    var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
    query.merge(place.query) { _, new in new }
    return query
  }
}
