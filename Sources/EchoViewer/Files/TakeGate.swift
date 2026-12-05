import EchoLink
import EchoWire

/// Whether this Mac takes the files the other Mac sends for a fetch: only exactly what it offered, so what was judged
/// against the limit, or shown beside Bring, is what may come, and only when they leave a gigabyte of room; a picture
/// is held in memory and asks for none.
public enum TakeGate {
  /// The answer to the other Mac's offer.
  public enum Answer: Equatable, Sendable {
    /// Accepted.
    case take
    /// Refused, for this reason.
    case refuse(FileRefusal)
    /// Not what was offered: a bad entry.
    case fail(FileFailure)
  }

  /// The answer to the offer that starts a fetched transfer.
  ///
  /// - Parameters:
  ///   - offer: The offer on the stream.
  ///   - offered: What the other Mac offered on the control lane.
  ///   - room: The room left where files arrive, nil when it can't be read; a picture doesn't look at it.
  /// - Returns: The answer.
  public static func answer(to offer: FileOffer, offered: FilesOffered, room: Int64?) -> Answer {
    guard offer.purpose == offered.purpose, offer.items == offered.items, offer.bytes == offered.bytes,
      offer.name == offered.name
    else {
      return .fail(.badEntry)
    }
    if offer.purpose == .pastedPicture {
      return .take
    }
    return fits(offer, in: room)
  }

  /// The answer to the offer that starts the transfer of a drag out of the picture, which counts its items and bytes
  /// only now: of that purpose, named as its first item was, and fitting with a gigabyte to spare. That the items at
  /// the top are the ones offered is checked as they arrive.
  ///
  /// - Parameters:
  ///   - offer: The offer on the stream.
  ///   - drag: What the other Mac offered on the control lane.
  ///   - room: The room left where files arrive, nil when it can't be read.
  /// - Returns: The answer.
  public static func answer(to offer: FileOffer, dragged drag: DragOffered, room: Int64?) -> Answer {
    guard offer.purpose == .dragged, offer.name == drag.items.first?.name, offer.items >= drag.items.count else {
      return .fail(.badEntry)
    }
    return fits(offer, in: room)
  }

  private static func fits(_ offer: FileOffer, in room: Int64?) -> Answer {
    guard let room else {
      return .refuse(.cantUseFolder)
    }
    return Room.fits(offer.bytes, in: room) ? .take : .refuse(.noRoom)
  }
}
