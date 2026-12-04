import EchoWire

/// The receiver's side of one transfer it accepted: each entry checked by ``FileIntake`` before it is made, a file's
/// data, or its packed slices unpacked by ``FileUnpacking``, written as it comes, credit given back for the bytes on
/// the wire as they are taken, links made last, after every file, and each folder left as it came once everything in
/// it is. A failure throws everything away.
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

  // How the open file's bytes come, as its first data or packed slice says; the other kind then breaks the rules.
  private enum Coming {
    case raw
    case packed(FileUnpacking, FileIntake.Open)
  }

  private struct Receiver {
    let stream: SideStream<FileMessage>
    let store: FileStore
    var intake: FileIntake
    var credit = SideCredit()
    var times = FileTimes()
    var writing: FileWrite?
    var coming: Coming?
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
        let failure: FileFailure?
        switch message {
        case .entry(let entry):
          failure = finishPacked() ?? take(entry)
        case .data(let data):
          failure = take(data)
        case .packed(let packed):
          failure = take(packed)
        case .done:
          if let failure = finishPacked() {
            return await fail(failure)
          }
          return await land()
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
      guard credit.add(SideCredit.cost(of: .entry(entry))) else {
        return .badEntry
      }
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
      guard credit.add(SideCredit.cost(of: .data(data))), let open = intake.open else {
        return .badEntry
      }
      switch coming {
      case .packed:
        return .badEntry
      case .raw:
        break
      case nil:
        coming = .raw
      }
      if let failure = intake.take(data: data.bytes.count) {
        return failure
      }
      guard writing?.write(data.bytes) == true else {
        return .couldntWrite
      }
      guard intake.open == nil else {
        return nil
      }
      coming = nil
      return close(open.path, .file(size: 0, runs: open.runs), open.changed)
    }

    // A slice of the open file's stream: the file stays open until its stream is over, even once all its bytes are
    // out, as the stream's end may still be to come.
    private mutating func take(_ packed: FilePacked) -> FileFailure? {
      guard credit.add(SideCredit.cost(of: .packed(packed))) else {
        return .badEntry
      }
      let unpacking: FileUnpacking
      switch coming {
      case .raw:
        return .badEntry
      case .packed(let open, _):
        unpacking = open
      case nil:
        guard let open = intake.open, let writing else {
          return .badEntry
        }
        do {
          unpacking = try FileUnpacking(into: writing, size: open.left)
        } catch {
          return error.failure
        }
        coming = .packed(unpacking, open)
      }
      do {
        let wrote = try unpacking.take(packed.bytes)
        return wrote > 0 ? intake.take(data: wrote) : nil
      } catch {
        return error.failure
      }
    }

    // Anything but a slice came: the packed file's stream is over, and it must have ended exactly at the file's size.
    private mutating func finishPacked() -> FileFailure? {
      guard case .packed(let unpacking, let open) = coming else {
        return nil
      }
      coming = nil
      do {
        let wrote = try unpacking.finish()
        if wrote > 0, let failure = intake.take(data: wrote) {
          return failure
        }
      } catch {
        return error.failure
      }
      guard intake.open == nil else {
        return .badEntry
      }
      return close(open.path, .file(size: 0, runs: open.runs), open.changed)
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
