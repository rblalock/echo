import EchoWire
import Foundation

/// The receiver's side of one transfer it accepted: each entry checked by ``FileIntake`` before it is made, a file's
/// data written as it comes, a packed block collected by ``FileUnpacking`` and its entries and data then taken as if
/// they had come in its place, credit given back for the bytes on the wire as they are taken, links made last, after
/// every file, and each folder left as it came once everything in it is. A failure throws everything away, with the
/// block it was collecting; a stream that ends before done leaves what was written, for the caller to keep or throw
/// away, and a later stream takes it up with ``resume(_:on:cancelling:lingering:progress:)``.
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
  /// cancelling the task, as the session ending does, cuts the transfer.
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
    await run(
      PartialArrival(offer, store: store),
      resumed: nil,
      on: stream,
      cancelling: cancelling,
      lingering: lingering,
      progress: progress
    )
  }

  /// Takes up a transfer the link cut, on a stream that resumes it: says where it stands, with the SHA-256 of what it
  /// wrote of the file it was in, read back, then goes on as ``receive(_:on:into:cancelling:lingering:progress:)``
  /// does, from where the sender says. `resume` was sent first, by the viewer: the caller, when it is this Mac.
  ///
  /// - Parameters:
  ///   - partial: What was kept of it.
  ///   - stream: The stream that resumes it; the caller answers and ends it after.
  ///   - cancelling: Handed the call that cancels this transfer; a cancel once it has ended changes nothing.
  ///   - lingering: Waits as long as a sender is given to end its direction once the person cancelled.
  ///   - progress: Told the bytes of files taken so far, those kept included.
  /// - Returns: How it ended: refused too when the sender no longer has it.
  public static func resume(
    _ partial: PartialArrival,
    on stream: SideStream<FileMessage>,
    cancelling: (@escaping @Sendable () -> Void) -> Void = { _ in },
    lingering: @escaping @Sendable () async -> Void = {},
    progress: @escaping @Sendable (UInt64) -> Void = { _ in }
  ) async -> FileArrival {
    var partial = partial
    let held = partial.readBack()
    do {
      try await stream.send(.held(held))
    } catch {
      return .cut(partial)
    }
    return await run(
      partial,
      resumed: FileResume(offer: partial.offer),
      on: stream,
      cancelling: cancelling,
      lingering: lingering,
      progress: progress
    )
  }

  private static func run(
    _ partial: PartialArrival,
    resumed: FileResume?,
    on stream: SideStream<FileMessage>,
    cancelling: (@escaping @Sendable () -> Void) -> Void,
    lingering: @escaping @Sendable () async -> Void,
    progress: @escaping @Sendable (UInt64) -> Void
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
        partial,
        resumed: resumed,
        stream: stream,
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
    switch arrival {
    case .failed, .refused:
      partial.store.discard()
    case .arrived, .cut:
      break
    }
    return arrival
  }

  private struct Receiver {
    let stream: SideStream<FileMessage>
    let ask: AsyncStream<Void>.Continuation
    var heard: AsyncStream<Heard>.Iterator
    let progress: @Sendable (UInt64) -> Void
    // Whether a read was asked for that hasn't come back.
    var asking = false
    // What was taken so far, and where it is written.
    var kept: PartialArrival
    // The resume this Mac said where it stands in, until the sender says where it goes on from.
    var resumed: FileResume?
    var credit = SideCredit()
    var times = FileTimes()
    var writing: FileWrite?
    // The block arriving, from its header until its last slice is taken.
    var block: FileUnpacking?

    init(
      _ kept: PartialArrival,
      resumed: FileResume?,
      stream: SideStream<FileMessage>,
      ask: AsyncStream<Void>.Continuation,
      heard: AsyncStream<Heard>.Iterator,
      progress: @escaping @Sendable (UInt64) -> Void
    ) {
      self.kept = kept
      self.resumed = resumed
      self.stream = stream
      self.ask = ask
      self.heard = heard
      self.progress = progress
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
          return cut()
        }
        times.waiting += .now - waited
        let handing = ContinuousClock.now
        // Credit counts what came on the lane, so what a block holds costs nothing more.
        guard credit.add(SideCredit.cost(of: message ?? .done)) else {
          return await fail(.badEntry)
        }
        // Until the sender says where it goes on from, only that, its refusal or its end may come; while a block is
        // arriving, nothing but its slices, or the end of the transfer.
        if let resumed {
          switch message {
          case .from, .failed, nil:
            break
          case .refuse(let refusal) where !resumed.sharedMacReceives && resumed.allows(refusal):
            return .refused(refusal)
          default:
            return await fail(.badEntry)
          }
        } else if block != nil {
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
        case .from(let from) where resumed != nil:
          failure = take(from)
        case .failed(let failure):
          return .failed(failure)
        case nil:
          return cut()
        case .offer, .fetch, .accept, .refuse, .landed, .credit, .resume, .held, .from:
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
            return cut()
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

    // The sender goes on from the place held, or from the start of its item: what was written of that item is cut back
    // to there, and the file opened again to go on.
    private mutating func take(_ from: FileFrom) -> FileFailure? {
      resumed = nil
      if let failure = kept.resume(from: from.offset) {
        return failure
      }
      guard let open = kept.intake.open else {
        return nil
      }
      writing = kept.store.reopen(open.path, from.offset)
      return writing == nil ? .couldntWrite : nil
    }

    private mutating func take(_ entry: FileEntry) -> FileFailure? {
      let again = kept.intake.reopened
      if let failure = kept.intake.take(entry) {
        return failure
      }
      guard !again else {
        return nil
      }
      let path = entry.path.parts
      switch entry.item {
      case .folder:
        guard kept.store.folder(path) else {
          return .couldntWrite
        }
        kept.folders.append((path, entry.changed))
      case .file(let size, _):
        guard let file = kept.store.file(path) else {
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
      guard let open = kept.intake.open else {
        return .badEntry
      }
      if let failure = kept.intake.take(data: bytes.count) {
        return failure
      }
      guard writing?.write(bytes) == true else {
        return .couldntWrite
      }
      kept.written += UInt64(bytes.count)
      progress(kept.written)
      guard kept.intake.open == nil else {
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
      guard closed, kept.store.settle(path, item, changed) else {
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
      if let failure = kept.intake.done() {
        return await fail(failure)
      }
      for link in kept.intake.links where !kept.store.link(link.path, link.target) {
        return await fail(.couldntWrite)
      }
      for folder in kept.folders.reversed() where !kept.store.settle(folder.path, .folder, folder.changed) {
        return await fail(.couldntWrite)
      }
      return .arrived(kept.intake.roots)
    }

    // The stream ended before done: what was written stays, the file open closed and a block half there dropped.
    private mutating func cut() -> FileArrival {
      _ = writing?.close()
      writing = nil
      block = nil
      return .cut(kept)
    }

    private func fail(_ failure: FileFailure) async -> FileArrival {
      _ = writing?.close()
      try? await stream.send(.failed(failure))
      return .failed(failure)
    }
  }
}
