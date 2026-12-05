import Foundation

extension FileMessage: LaneMessage {
  private static let acceptKind: UInt8 = 2
  private static let doneKind: UInt8 = 6

  /// The file lane.
  public static let lane = Lane.file

  /// Reads a file message from its kind and body.
  ///
  /// - Parameters:
  ///   - kind: The kind from its header.
  ///   - body: The bytes after its header.
  /// - Returns: The message.
  /// - Throws: ``WireError`` when the kind or the body isn't a file message.
  public static func decode(kind: UInt8, body: Data) throws(WireError) -> FileMessage {
    switch kind {
    case FileOffer.kind: .offer(try Framing.decode(FileOffer.self, from: body))
    case FileFetch.kind: .fetch(try Framing.decode(FileFetch.self, from: body))
    case acceptKind: try accept(body)
    case FileRefusal.kind: .refuse(try Framing.decode(FileRefusal.self, from: body))
    case FileEntry.kind: .entry(try Framing.decode(FileEntry.self, from: body))
    case FileData.kind: .data(try Framing.decode(FileData.self, from: body))
    case FilePacked.kind: .packed(try Framing.decode(FilePacked.self, from: body))
    case FileBlock.kind: .block(try Framing.decode(FileBlock.self, from: body))
    case doneKind: try done(body)
    case FileLanding.kind: .landed(try Framing.decode(FileLanding.self, from: body))
    case FileFailure.kind: .failed(try Framing.decode(FileFailure.self, from: body))
    case FileCredit.kind: .credit(try Framing.decode(FileCredit.self, from: body))
    case FileResume.kind: .resume(try Framing.decode(FileResume.self, from: body))
    case FileHeld.kind: .held(try Framing.decode(FileHeld.self, from: body))
    case FileFrom.kind: .from(try Framing.decode(FileFrom.self, from: body))
    default: throw .unknownKind(kind)
    }
  }

  /// The message as it goes on the file lane.
  public func encoded() -> Data {
    switch self {
    case .offer(let message): Framing.encode(message)
    case .fetch(let message): Framing.encode(message)
    case .accept: Framing.encode(kind: Self.acceptKind)
    case .refuse(let message): Framing.encode(message)
    case .entry(let message): Framing.encode(message)
    case .data(let message): Framing.encode(message)
    case .packed(let message): Framing.encode(message)
    case .block(let message): Framing.encode(message)
    case .done: Framing.encode(kind: Self.doneKind)
    case .landed(let message): Framing.encode(message)
    case .failed(let message): Framing.encode(message)
    case .credit(let message): Framing.encode(message)
    case .resume(let message): Framing.encode(message)
    case .held(let message): Framing.encode(message)
    case .from(let message): Framing.encode(message)
    }
  }

  private static func accept(_ body: Data) throws(WireError) -> FileMessage {
    try Framing.decodeEmpty(body)
    return .accept
  }

  private static func done(_ body: Data) throws(WireError) -> FileMessage {
    try Framing.decodeEmpty(body)
    return .done
  }
}
