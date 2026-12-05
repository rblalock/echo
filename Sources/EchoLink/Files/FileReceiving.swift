import EchoWire
import Foundation

/// The receiver's side of one transfer it accepted: each entry checked by ``FileIntake`` before it is made, a file's
/// data written as it comes, a packed block collected by ``FileUnpacking`` and its entries and data then taken as if
/// they had come in its place, credit given back for the bytes on the wire as they are taken, links made last, after
/// every file, and each folder left as it came once everything in it is. A failure throws everything away, with the
/// block it was collecting.
public enum FileReceiving {
  // What the receiver hears: the message it asked the stream for, the person cancelling, or the wait for a sender to
  // answer a cancel running out.
  private enum Heard {
    case read(Result<FileMessage?, LinkError>)
    case cancelled
    case overdue
  }

  /// Receives a transfer, after its accept was sent.
  ///
  /// The person cancels through the call `cancelling` is handed: the sender is told at once, even while it sends
  /// nothing, and everything is thrown away. A read then still waiting on the sender is left to come back, as the
  /// sender ends its direction once told, until `lingering` returns: cutting it short would end the stream under the
  /// failure just sent. Never by cancelling the task, which would end the stream before the other Mac is told;
  /// cancelling the task, as the session ending does, drops the transfer.
  ///
  /// - Parameters:
  ///   - offer: What was offered.
  ///   - stream: The transfer's stream; the caller answers and ends it after.
  ///   - store: Where it is written.
  ///   - cancelling: Handed the call that cancels this transfer; a cancel once it has ended changes nothing.
  ///   - lingering: Waits as long as a sender is given to end its direction once the person cancelled.
  ///   - progress: Told the bytes of files taken so far.
  /// - Returns: How it ended; on a failure here, the sender was told.
  public static func receive(
    _ offer: FileOffer,
    on stream: SideStream<FileMessage>,
    into store: FileStore,
    cancelling: (@escaping @Sendable () -> Void) -> Void = { _ in },
    lingering: @escaping @Sendable () async -> Void = {},
    progress: @escaping @Sendable (UInt64) -> Void = { _ in }
  ) async -> FileArrival {
    let (asks, ask) = AsyncStream<Void>.makeStream()
    let (heard, hear) = AsyncStream<Heard>.makeStream()
    cancelling { hear.yield(.cancelled) }
    let arrival = await withTaskGroup(of: Void.self) { group in
      // The one reader of the stream: a message each time the receiver asks, so at most one waits unread here, and a
      // read is under way only while the receiver waits for it. So ending the reader once the receiver has decided
      // cuts short no read, but one a cancel overtook that didn't come back in time.
      group.addTask {
        for await _ in asks {
          do throws(LinkError) {
            hear.yield(.read(.success(try await stream.next())))
          } catch {
            hear.yield(.read(.failure(error)))
          }
        }
      }
      var receiver = Receiver(
        offer: offer,
        stream: stream,
        store: store,
        ask: ask,
        heard: heard.makeAsyncIterator(),
        progress: progress
      )
      let arrival = await receiver.run()
      Log.files.notice("Files timed, receiving \(receiver.times.receiving, privacy: .public)")
      ask.finish()
      if receiver.asking {
        group.addTask {
          await lingering()
          hear.yield(.overdue)
        }
        await receiver.answered()
      }
      hear.finish()
      group.cancelAll()
      return arrival
    }
    if case .arrived = arrival {
      return arrival
    }
    store.discard()
    return arrival
  }

  private struct Receiver {
    let stream: SideStream<FileMessage>
    let store: FileStore
    let ask: AsyncStream<Void>.Continuation
    var heard: AsyncStream<Heard>.Iterator
    let progress: @Sendable (UInt64) -> Void
    // Whether a read was asked for that hasn't come back.
    var asking = false
    var intake: FileIntake
    // The bytes of files written so far.
    var taken: UInt64 = 0
    var credit = SideCredit()
    var times = FileTimes()
    var writing: FileWrite?
    // The block arriving, from its header until its last slice is taken.
    var block: FileUnpacking?
    // Folders, in the order they came, to be left as they came once everything is in them.
    var folders: [(path: [String], changed: UInt64)] = []

    init(
      offer: FileOffer,
      stream: SideStream<FileMessage>,
      store: FileStore,
      ask: AsyncStream<Void>.Continuation,
      heard: AsyncStream<Heard>.Iterator,
      progress: @escaping @Sendable (UInt64) -> Void
    ) {
      self.stream = stream
      self.store = store
      self.ask = ask
      self.heard = heard
      self.progress = progress
      intake = FileIntake(offer)
    }

    mutating func run() async -> FileArrival {
      while true {
        let message: FileMessage?
        let waited = ContinuousClock.now
        ask.yield()
        asking = true
        let answer = await heard.next(isolation: #isolation)
        if case .read = answer {
          asking = false
        }
        switch answer {
        case .read(.success(let read)):
          message = read
        case .read(.failure(.garbled)):
          return await fail(.badEntry)
        case .cancelled:
          let failed = await fail(.cancelled)
          try? await stream.finish()
          return failed
        // The stream closed, or the session ended under the transfer; overdue is heard only once the receiver decided.
        case .read(.failure), .overdue, nil:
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
        case .offer, .fetch, .accept, .refuse, .landed, .credit:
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

    // Waits for the read a cancel overtook to come back, or for the wait for it to run out.
    mutating func answered() async {
      while case .cancelled = await heard.next(isolation: #isolation) {
        continue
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
      taken += UInt64(bytes.count)
      progress(taken)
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
