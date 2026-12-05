/// Whether files fit where they arrive: they must leave a gigabyte free, so files coming from the other Mac never fill
/// the disk.
public enum Room {
  /// The room a transfer must leave, in bytes.
  public static let spare: UInt64 = 1_000_000_000

  /// Whether bytes fit in the room and leave ``spare``, without overflowing whatever the numbers.
  ///
  /// - Parameters:
  ///   - bytes: The bytes offered.
  ///   - room: The room left.
  /// - Returns: Whether they fit.
  public static func fits(_ bytes: UInt64, in room: Int64) -> Bool {
    guard room > 0 else {
      return false
    }
    let room = UInt64(room)
    return room > spare && room - spare > bytes
  }
}
