import Synchronization

/// The newest serial the list of paired Macs was saved under, kept where no other program can lower it, so an older
/// signed copy of the list, such as the one from before a Mac was forgotten, can't be put back.
public struct SealCounter: Sendable {
  /// The newest serial; zero when none was kept yet, nil when the Keychain can't be read now.
  let read: @Sendable () -> UInt64?
  let write: @Sendable (UInt64) -> Void

  /// A counter that lives only in memory, for tests and previews; it starts at zero.
  ///
  /// - Returns: The counter.
  public static func unsaved() -> SealCounter {
    let value = Mutex<UInt64>(0)
    return SealCounter(read: { value.withLock { $0 } }, write: { new in value.withLock { $0 = new } })
  }
}
