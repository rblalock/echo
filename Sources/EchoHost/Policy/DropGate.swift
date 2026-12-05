import EchoLink
import EchoWire

/// Whether this Mac takes files the viewer offers, dropped or pasted: only while the viewer may control it and Echo
/// may post here, not while the screen is locked, and only when they leave a gigabyte of room; a pasted picture only
/// when it is one, and small enough to hold in memory.
enum DropGate {
  /// Why an offer is refused, or nil to take it.
  ///
  /// - Parameters:
  ///   - offer: The offer.
  ///   - mayDrop: Whether the viewer may control this Mac now, and Echo may post here.
  ///   - locked: Whether the screen is locked.
  ///   - room: The room left where files arrive, nil when it can't be read; a picture doesn't look at it.
  ///   - written: The bytes of files already written, taking up a drop the link cut: only the rest needs room.
  /// - Returns: The refusal, or nil.
  static func refusal(
    for offer: FileOffer,
    mayDrop: Bool,
    locked: Bool,
    room: Int64?,
    written: UInt64 = 0
  ) -> FileRefusal? {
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
    return Room.fits(offer.bytes - min(written, offer.bytes), in: room) ? nil : .noRoom
  }
}
