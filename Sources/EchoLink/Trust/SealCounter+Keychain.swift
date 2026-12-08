import Foundation

extension SealCounter {
  private static let service = "dev.theiskaa.echo.paired-serial"

  /// The counter kept in the Keychain beside this Mac's key, which only Echo, signed as it is, may change.
  ///
  /// - Parameter place: The keychain the key is in.
  /// - Returns: The counter.
  static func keychain(in place: KeychainPlace) -> SealCounter {
    let item = KeychainItem(service: service, in: place)
    // The list is saved either way; without the serial kept, only an older copy put back goes unnoticed.
    return SealCounter(read: { serial(item.read()) }, write: { item.write($0.bigEndianBytes) })
  }

  /// Deletes the counter, once a new key in another keychain has taken over.
  ///
  /// - Parameter place: The keychain it is in.
  static func forget(in place: KeychainPlace) {
    KeychainItem(service: service, in: place)
      .delete()
  }

  /// The serial a read gives: zero only when there is no item yet; nil, unknown, for any failure or for bytes that
  /// aren't a serial, so a failure can't reset it.
  ///
  /// - Parameter read: What the Keychain gave.
  /// - Returns: The serial, or nil when unknown.
  static func serial(_ read: KeychainRead) -> UInt64? {
    switch read {
    case .absent:
      0
    case .unreadable:
      nil
    case .found(let data):
      data.count == MemoryLayout<UInt64>.size ? data.reduce(0) { $0 << 8 | UInt64($1) } : nil
    }
  }
}
