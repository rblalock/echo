import EchoWire
import Foundation

/// Whether this Mac takes files the viewer offers, dropped or pasted: only while the viewer may control it and Echo
/// may post here, not while the screen is locked, and only when they leave a gigabyte of room; a pasted picture only
/// when it is one, and small enough to hold in memory.
enum DropGate {
  /// The room a transfer must leave, in bytes, so files dropped never fill the disk.
  static let spare: UInt64 = 1_000_000_000
  /// The most a pasted picture may take, in bytes: it is held in memory, never written, until it is on the clipboard.
  static let longestPicture: UInt64 = 64 << 20
  // The eight bytes every PNG starts with.
  private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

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
      guard offer.items == 1 else {
        return .tooManyItems
      }
      return offer.bytes <= longestPicture ? nil : .noRoom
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

  /// Whether a pasted picture's bytes are a PNG, as the clipboard here is told they are; anything else isn't put there.
  ///
  /// - Parameter bytes: The bytes that arrived.
  /// - Returns: Whether they start as a PNG does.
  static func isPNG(_ bytes: Data) -> Bool {
    bytes.starts(with: pngSignature)
  }
}
