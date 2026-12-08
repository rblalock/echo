import Foundation
import Synchronization

/// Where the signed list of paired Macs is kept: a Keychain item beside its serial, which an uninstaller that moves
/// Echo's files away never reaches.
public struct ListKeeping: Sendable {
  /// What is kept now.
  let read: @Sendable () -> KeychainRead
  /// Keeps new bytes in place of the old; throws ``LinkError/pairedMacsUnsaved`` when they can't be kept.
  let write: @Sendable (Data) throws(LinkError) -> Void

  /// A place that lives only in memory, for tests; it starts empty.
  ///
  /// - Returns: The place.
  public static func unsaved() -> ListKeeping {
    let kept = Mutex<Data?>(nil)
    return ListKeeping(
      read: {
        guard let data = kept.withLock({ $0 }) else {
          return .absent
        }
        return .found(data)
      },
      write: { data in kept.withLock { $0 = data } }
    )
  }
}
