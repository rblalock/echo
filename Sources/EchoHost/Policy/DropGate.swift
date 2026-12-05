import EchoLink
import EchoWire

/// Whether this Mac takes files the viewer offers, dropped or pasted: only while the viewer may control it and Echo
/// may post here, not while the screen is locked, and only when they leave a gigabyte of room; a pasted picture only
/// when it is one, and small enough to hold in memory.
enum DropGate {
  /// The room a transfer must leave, in bytes, so files dropped never fill the disk.
  static let spare: UInt64 = 1_000_000_000

  /// Why an offer is refused, or nil to take it.
  ///
  /// - Parameters:
  ///   - offer: The offer.
  ///   - mayDrop: Whether the viewer may control this Mac now, and Echo may post here.
  ///   - locked: Whether the screen is locked.
  ///   - room: The room left where files arrive, nil when it can't be read; a picture doesn't look at it.
  /// - Returns: The refusal, or nil.
  static func refusal(for offer: FileOffer, mayDrop: Bool, locked: Bool, room: Int64?) -> FileRefusal? {
    if locked {
      return .locked
    }
    guard mayDrop else {
      return .notAllowed
    }
    if offer.purpose == .pastedPicture {
      return offer.bytes <= HeldPicture.longest ? nil : .noRoom
    }
    guard let room else {
      return .cantUseFolder
    }
    return fits(offer.bytes, in: room) ? nil : .noRoom
  }

  /// Whether bytes fit in the room and leave ``spare``, without overflowing whatever the numbers.
  ///
  /// - Parameters:
  ///   - bytes: The bytes offered.
  ///   - room: The room left.
  /// - Returns: Whether they fit.
  static func fits(_ bytes: UInt64, in room: Int64) -> Bool {
    guard room > 0 else {
      return false
    }
    let room = UInt64(room)
    return room > spare && room - spare > bytes
  }
}
