import Foundation

extension ListKeeping {
  private static let service = "dev.theiskaa.echo.paired-list"

  /// The list kept in the Keychain beside this Mac's key and the list's serial: in the data protection keychain when
  /// Echo is signed with its access group, where only Echo can reach it, else in the login keychain.
  ///
  /// - Returns: The place.
  public static func keychain() -> ListKeeping {
    keychain(in: .available)
  }

  // The same, in a keychain chosen by the caller.
  static func keychain(in place: KeychainPlace) -> ListKeeping {
    let item = KeychainItem(service: service, in: place)
    return ListKeeping(
      read: { item.read() },
      write: { data throws(LinkError) in
        guard item.write(data) else {
          throw .pairedMacsUnsaved
        }
      }
    )
  }

  /// Deletes the list, once a new key in another keychain has taken over.
  ///
  /// - Parameter place: The keychain it is in.
  static func forget(in place: KeychainPlace) {
    KeychainItem(service: service, in: place)
      .delete()
  }
}
