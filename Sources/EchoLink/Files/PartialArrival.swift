import EchoWire
import Foundation

/// A transfer whose stream ended before done, as its receiver keeps it: what was offered, where it is written, and
/// what came, so a later stream can take it up where it stopped.
public struct PartialArrival: Sendable {
  /// What was offered.
  public let offer: FileOffer
  /// Where it is written.
  public private(set) var store: FileStore
  /// The bytes of files written.
  public internal(set) var written: UInt64 = 0
  var intake: FileIntake
  // Folders, in the order they came, to be left as they came once everything is in them.
  var folders: [(path: [String], changed: UInt64)] = []

  init(_ offer: FileOffer, store: FileStore) {
    self.offer = offer
    self.store = store
    intake = FileIntake(offer)
  }

  /// Where it stands: every item before `item` came whole, and `offset` bytes of that item were written.
  public var held: (item: UInt32, offset: UInt64) {
    intake.held
  }

  /// The same transfer, written from now on where its folder moved to.
  ///
  /// - Parameter store: The store at the new place.
  /// - Returns: The transfer.
  public func moved(to store: FileStore) -> PartialArrival {
    var moved = self
    moved.store = store
    return moved
  }

  // The sender goes on from the place held, or from the start of its item: the bytes written of it count from there.
  mutating func resume(from offset: UInt64) -> FileFailure? {
    let before = intake.held.offset
    if let failure = intake.resume(from: offset) {
      return failure
    }
    written -= before - offset
    return nil
  }

  // Where it stands, as the sender is told, with the SHA-256 of the bytes written of the file it was in, read back.
  // When they can't be, it holds none of that file from now, so the sender can only send it again from its start.
  mutating func readBack() -> FileHeld {
    let (item, offset) = intake.held
    let file = offset > 0 ? intake.open.flatMap { store.read($0.path) } : nil
    defer { file?.close() }
    guard let digest = file.flatMap({ FilePrefix.digest(of: $0, count: offset) }) else {
      _ = resume(from: 0)
      return FileHeld(item: item, offset: 0, digest: FilePrefix.empty)
    }
    return FileHeld(item: item, offset: offset, digest: digest)
  }
}
