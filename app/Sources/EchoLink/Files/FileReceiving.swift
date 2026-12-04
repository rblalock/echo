import EchoWire
import Foundation

/// The receiver's side of one transfer it accepted: each entry checked by ``FileIntake`` before it is made, a file's
/// data written as it comes, a packed block collected by ``FileUnpacking`` and its entries and data then taken as if
/// they had come in its place, credit given back for the bytes on the wire as they are taken, links made last, after
/// every file, and each folder left as it came once everything in it is. A failure throws everything away, with the
/// block it was collecting.
public enum FileReceiving {
  /// Receives a transfer, after its accept was sent.
  ///
  /// - Parameters:
  ///   - offer: What was offered.
  ///   - stream: The transfer's stream; the caller answers and ends it after.
  ///   - store: Where it is written.
  /// - Returns: How it ended; on a failure here, the sender was told.
  public static func receive(
    _ offer: FileOffer,
    on stream: SideStream<FileMessage>,
    into store: FileStore
  ) async -> FileArrival {
    var receiver = Receiver(offer: offer, stream: stream, store: store)
    let arrival = await receiver.run()
    Log.files.notice("Files timed, receiving \(receiver.times.receiving, privacy: .public)")
    if case .arrived = arrival {
      return arrival
    }
    store.discard()
    return arrival
  }

  private struct Receiver {
    let stream: SideStream<FileMessage>
    let store: FileStore
    var intake: FileIntake
    var credit = SideCredit()
    var times = FileTimes()
    var writing: FileWrite?
    // The block arriving, from its header until its last slice is taken.
    var block: FileUnpacking?
    // Folders, in the order they came, to be left as they came once everything is in them.
    var folders: [(path: [String], changed: UInt64)] = []

    init(offer: FileOffer, stream: SideStream<FileMessage>, store: FileStore) {
      self.stream = stream
      self.store = store
      intake = FileIntake(offer)
    }

    mutating func run() async -> FileArrival {
      while true {
        let message: FileMessage?
        let waited = ContinuousClock.now
        do {
          message = try await stream.next()
        } catch .garbled {
          return await fail(.badEntry)
        } catch {
          return .dropped
        }
        times.waiting += .now - waited
        let handing = ContinuousClock.now
        // Credit counts what came on the lane, so what a block holds costs nothing more.
        guard credit.add(SideCredit.cost(of: message ?? .done)) else {
          return await fail(.badEntry)
        }
        // While a block is arriving nothing but its slices may come, or the end of the transfer.
        if block != nil {
          switch message {
          case .packed, .failed, nil:
            break
          default:
            return await fail(.badEntry)
          }
        }
        let failure: FileFailure?
        switch message {
        case .entry(let entry):
          failure = take(entry)
        case .data(let data):
          failure = take(data)
        case .block(let header):
          block = FileUnpacking(header)
          failure = nil
        case .done:
          return await land()
        case .packed(let packed):
          failure = take(packed)
        case .failed(let failure):
          return .failed(failure)
        case nil:
          return .dropped
        case .offer, .accept, .refuse, .landed, .credit:
          return await fail(.badEntry)
        }
        times.handing += .now - handing
        if let failure {
          return await fail(failure)
        }
        if let more = credit.wrote(SideCredit.cost(of: message ?? .done)) {
          times.credits += 1
          do {
            try await stream.send(.credit(more))
          } catch {
            return .dropped
          }
        }
      }
    }

    private mutating func take(_ entry: FileEntry) -> FileFailure? {
      if let failure = intake.take(entry) {
        return failure
      }
      let path = entry.path.parts
      switch entry.item {
      case .folder:
        guard store.folder(path) else {
          return .couldntWrite
        }
        folders.append((path, entry.changed))
      case .file(let size, _):
        guard let file = store.file(path) else {
          return .couldntWrite
        }
        writing = file
        if size == 0 {
          return close(path, entry.item, entry.changed)
        }
      case .link:
        break
      }
      return nil
    }

    private mutating func take(_ data: FileData) -> FileFailure? {
      take(bytes: data.bytes)
    }

    // The open file's next bytes: one data message's, or a run of them from a block.
    private mutating func take(bytes: Data) -> FileFailure? {
      guard let open = intake.open else {
        return .badEntry
      }
      if let failure = intake.take(data: bytes.count) {
        return failure
      }
      guard writing?.write(bytes) == true else {
        return .couldntWrite
      }
      guard intake.open == nil else {
        return nil
      }
      return close(open.path, .file(size: 0, runs: open.runs), open.changed)
    }

    // A slice of the block arriving; once it is whole, its entries and data in order, as if they had come in its place.
    private mutating func take(_ packed: FilePacked) -> FileFailure? {
      // Kept in place: a copy taken out first would share the bytes so far, and each slice would copy them all again.
      guard block?.take(packed.bytes) == true, let unpacking = block else {
        return .badEntry
      }
      guard unpacking.isWhole else {
        return nil
      }
      block = nil
      let unpacked = ContinuousClock.now
      let messages = unpacking.messages()
      times.unpacking += .now - unpacked
      // A run of data is written at once: a block of tiny data messages would otherwise be a write for each.
      guard let messages, let parts = FileStep.parts(of: messages) else {
        return .badEntry
      }
      for part in parts {
        let failure: FileFailure? =
          switch part {
          case .entry(let entry): take(entry)
          case .bytes(let bytes): take(bytes: bytes)
          }
        if let failure {
          return failure
        }
      }
      return nil
    }

    private mutating func close(_ path: [String], _ item: FileItem, _ changed: UInt64) -> FileFailure? {
      let closed = writing?.close() ?? false
      writing = nil
      guard closed, store.settle(path, item, changed) else {
        return .couldntWrite
      }
      return nil
    }

    // Done: every link now, and each folder as it came, the deepest first, as writing in it changes its date.
    private mutating func land() async -> FileArrival {
      // A block left open was cut short: done is refused while one is, as anything else is.
      guard block == nil else {
        return await fail(.badEntry)
      }
      if let failure = intake.done() {
        return await fail(failure)
      }
      for link in intake.links where !store.link(link.path, link.target) {
        return await fail(.couldntWrite)
      }
      for folder in folders.reversed() where !store.settle(folder.path, .folder, folder.changed) {
        return await fail(.couldntWrite)
      }
      return .arrived(intake.roots)
    }

    private func fail(_ failure: FileFailure) async -> FileArrival {
      _ = writing?.close()
      try? await stream.send(.failed(failure))
      return .failed(failure)
    }
  }
}
