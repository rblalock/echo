import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoLink

// A transfer cut short, then taken up on a new stream: the receiver says where it stands, the sender proves the bytes
// held are its file's, and what lands is the file whole.
struct FileResumeTests {
  private static let pace = FileSending.Pace(piece: { FileData.longest }, sent: { _ in 0 }, wait: { _ in })
  // The receiver here always ends its direction, so the wait for it never has to run out.
  private static let never: @Sendable () async -> Void = { try? await ManualClock.never(.seconds(1)) }
  private static let size = 1_000_000

  private static func offer(_ walk: FileWalk) throws -> FileOffer {
    try #require(
      FileOffer(purpose: .dropped, items: UInt32(walk.items.count), bytes: walk.bytes, name: walk.roots.first ?? "")
    )
  }

  // A store that counts the bytes written and calls `written` with the count so far after each write.
  private static func counting(_ store: FileStore, _ written: @escaping @Sendable (Int) -> Void) -> FileStore {
    let count = Mutex(0)
    let wrap: @Sendable (FileWrite) -> FileWrite = { opened in
      FileWrite(
        write: { bytes in
          let ok = opened.write(bytes)
          written(
            count.withLock { count in
              count += bytes.count
              return count
            }
          )
          return ok
        },
        close: opened.close
      )
    }
    var counted = store
    let (file, reopen) = (store.file, store.reopen)
    counted.file = { path in
      file(path)
        .map(wrap)
    }
    counted.reopen = { path, length in
      reopen(path, length)
        .map(wrap)
    }
    return counted
  }

  // Sends the walk until the receiver has written `cut` bytes, when the stream breaks under both: how each side ended.
  private static func cut(
    _ walk: FileWalk,
    from source: FileTree,
    into store: FileStore,
    after cut: Int
  ) async throws -> (sent: FileEnd, received: FileArrival) {
    let (viewer, host, close) = SideStream<FileMessage>.memoryPair()
    let offer = try offer(walk)
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: never,
      progress: { _ in }
    )
    guard case .offer(let offered) = try await host.next() else {
      Issue.record("no offer came")
      return (await sent, .failed(.badEntry))
    }
    try await host.send(.accept)
    let breaking = counting(store) { written in
      if written >= cut {
        close()
      }
    }
    let received = await FileReceiving.receive(offered, on: host, into: breaking)
    let end = await sent
    await viewer.end()
    await host.end()
    return (end, received)
  }

  // Takes up what was cut on a new stream, as the viewer resuming it would: how each side ended, and the bytes written
  // on the new stream.
  private static func resume(
    _ walk: FileWalk,
    from source: FileTree,
    _ partial: PartialArrival
  ) async throws -> (sent: FileEnd, received: FileArrival, written: Int) {
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.resume(FileResume(offer: partial.offer)))
    async let sent = FileSending.resume(
      walk,
      as: FileResume(offer: partial.offer),
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: never,
      progress: { _ in }
    )
    guard case .resume = try await host.next() else {
      Issue.record("no resume came")
      return (await sent, .failed(.badEntry), 0)
    }
    let written = Mutex(0)
    let counted = partial.moved(to: counting(partial.store) { count in written.withLock { $0 = count } })
    let received = await FileReceiving.resume(counted, on: host)
    if case .arrived(let roots) = received {
      try await host.send(.landed(FileLanding(outcome: .saved, name: roots.first ?? "")))
    }
    try? await host.finish()
    let end = await sent
    await viewer.end()
    await host.end()
    return (end, received, written.withLock { $0 })
  }

  private static func partial(_ arrival: FileArrival) throws -> PartialArrival {
    guard case .cut(let partial) = arrival else {
      Issue.record("not cut: \(arrival)")
      throw CancellationError()
    }
    return partial
  }

  @Test("a transfer cut inside a file lands whole after a resume, and only the rest crosses again")
  func insideFile() async throws {
    let bytes = Data.noise(Self.size)
    let source = FileTree([
      "/d": .folder, "/d/a": .file(bytes, runs: false), "/d/b": .file(Data("b".utf8), runs: false),
    ])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a"), URL(filePath: "/d/b")], source: source.source)
    let (sent, received) = try await Self.cut(walk, from: source, into: target.store(at: "/in"), after: 100_000)
    #expect(sent == .cut)
    let partial = try Self.partial(received)
    #expect(partial.held.item == 0 && partial.held.offset > 0 && partial.held.offset < UInt64(Self.size))
    let resumed = try await Self.resume(walk, from: source, partial)
    #expect(resumed.sent == .landed(FileLanding(outcome: .saved, name: "a")))
    #expect(resumed.received == .arrived(["a", "b"]))
    #expect(target.node("/in/a") == .file(bytes, runs: false))
    #expect(target.node("/in/b") == .file(Data("b".utf8), runs: false))
    #expect(resumed.written == Self.size - Int(partial.held.offset) + 1)
  }

  @Test("a file whose bytes changed at the same size since it was walked is sent again from its start")
  func changedBytes() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(.noise(Self.size), runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let (_, received) = try await Self.cut(walk, from: source, into: target.store(at: "/in"), after: 100_000)
    let partial = try Self.partial(received)
    let changed = Data.noise(Self.size, seed: 2)
    source.put(.file(changed, runs: false), at: "/d/a")
    let resumed = try await Self.resume(walk, from: source, partial)
    #expect(resumed.received == .arrived(["a"]))
    #expect(target.node("/in/a") == .file(changed, runs: false))
    #expect(resumed.written == Self.size)
  }

  @Test("a file whose size changed since it was walked fails the resume as unreadable, and nothing is kept")
  func changedSize() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(.noise(Self.size), runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let (_, received) = try await Self.cut(walk, from: source, into: target.store(at: "/in"), after: 100_000)
    let partial = try Self.partial(received)
    source.put(.file(.noise(Self.size + 1), runs: false), at: "/d/a")
    let resumed = try await Self.resume(walk, from: source, partial)
    #expect(resumed.sent == .failed(.couldntRead))
    #expect(resumed.received == .failed(.couldntRead))
    #expect(target.events.last == "discard /in")
  }

  @Test("a block half there when the transfer is cut is thrown away, and made again on the resume")
  func insideBlock() async throws {
    let bytes = Data.logLines(200_000)
    let source = FileTree(["/d": .folder, "/d/a": .file(bytes, runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let entry = try #require(walk.items.first?.entry)
    let messages: [FileMessage] = [.entry(entry), .data(try #require(FileData(bytes.prefix(FileData.longest))))]
    let unpacked = FileBlock.bytes(of: messages)
    let packed = try #require(FilePacking.pack(unpacked, with: .lzfse, room: unpacked.count))
    let block = try #require(FileBlock(method: .lzfse, unpacked: unpacked.count, packed: packed.count))
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.block(block))
    try await viewer.send(.packed(try #require(FilePacked(packed.prefix(packed.count / 2)))))
    try await viewer.finish()
    let partial = try Self.partial(await FileReceiving.receive(offer, on: host, into: target.store(at: "/in")))
    #expect(partial.held == (0, 0) && target.node("/in/a") == nil)
    let resumed = try await Self.resume(walk, from: source, partial)
    #expect(resumed.received == .arrived(["a"]))
    #expect(target.node("/in/a") == .file(bytes, runs: false))
  }

  @Test("a transfer cut after its last item goes on with done alone")
  func afterLastItem() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(Data("abc".utf8), runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let entry = try #require(walk.items.first?.entry)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.entry(entry))
    try await viewer.send(.data(try #require(FileData(Data("abc".utf8)))))
    try await viewer.finish()
    let partial = try Self.partial(
      await FileReceiving.receive(try Self.offer(walk), on: host, into: target.store(at: "/in"))
    )
    #expect(partial.held == (1, 0))
    let resumed = try await Self.resume(walk, from: source, partial)
    #expect(resumed.received == .arrived(["a"]) && resumed.written == 0)
  }

  @Test("a receiver refuses a sender going on from another offset than the one held or 0")
  func otherOffset() async throws {
    let target = FileTree()
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 9, name: "a"))
    let place = try #require(WirePath(["a"]))
    let entry = try #require(FileEntry(path: place, changed: 0, item: .file(size: 9, runs: false)))
    let (first, cut, _) = SideStream<FileMessage>.memoryPair()
    try await first.send(.entry(entry))
    try await first.send(.data(try #require(FileData(Data("1234".utf8)))))
    try await first.finish()
    let partial = try Self.partial(await FileReceiving.receive(offer, on: cut, into: target.store(at: "/in")))
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.from(FileFrom(offset: 2)))
    #expect(await FileReceiving.resume(partial, on: host) == .failed(.badEntry))
    #expect(try await viewer.next() == .held(FileHeld(item: 0, offset: 4, digest: try Self.digest("1234"))))
    #expect(try await viewer.next() == .failed(.badEntry))
  }

  @Test("a receiver that can't read back what it wrote of a file holds none of it, and takes it only from its start")
  func unreadableHeld() async throws {
    let target = FileTree()
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 9, name: "a"))
    let place = try #require(WirePath(["a"]))
    let entry = try #require(FileEntry(path: place, changed: 0, item: .file(size: 9, runs: false)))
    var store = target.store(at: "/in")
    store.read = { _ in nil }
    let (first, cut, _) = SideStream<FileMessage>.memoryPair()
    try await first.send(.entry(entry))
    try await first.send(.data(try #require(FileData(Data("1234".utf8)))))
    try await first.finish()
    let partial = try Self.partial(await FileReceiving.receive(offer, on: cut, into: store))
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.from(FileFrom(offset: 4)))
    #expect(await FileReceiving.resume(partial, on: host) == .failed(.badEntry))
    #expect(try await viewer.next() == .held(FileHeld(item: 0, offset: 0, digest: FilePrefix.empty)))
  }

  @Test("a sender told a place its walk doesn't have fails the transfer as a bad entry")
  func placeNotWalked() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(Data("abc".utf8), runs: false)])
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    for held in [
      FileHeld(item: 2, offset: 0, digest: FilePrefix.empty), FileHeld(item: 0, offset: 3, digest: FilePrefix.empty),
    ] {
      let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
      try await host.send(.held(held))
      let end = await FileSending.resume(
        walk,
        as: FileResume(offer: try Self.offer(walk)),
        on: viewer,
        source: source.source,
        pace: Self.pace,
        cancelling: { _ in },
        lingering: Self.never,
        progress: { _ in }
      )
      #expect(end == .failed(.badEntry))
    }
  }

  // What a receiver kept of a file of nine bytes cut after four, offered with `purpose`.
  private static func cutAfterFour(_ purpose: FilePurpose = .dropped, into target: FileTree) async throws
    -> PartialArrival
  {
    let offer = try #require(FileOffer(purpose: purpose, items: 1, bytes: 9, name: "a"))
    let place = try #require(WirePath(["a"]))
    let entry = try #require(FileEntry(path: place, changed: 0, item: .file(size: 9, runs: false)))
    let (first, cut, _) = SideStream<FileMessage>.memoryPair()
    try await first.send(.entry(entry))
    try await first.send(.data(try #require(FileData(Data("1234".utf8)))))
    try await first.finish()
    return try partial(await FileReceiving.receive(offer, on: cut, into: target.store(at: "/in")))
  }

  @Test("until the sender says where it goes on from, nothing else of the transfer may come")
  func fromFirst() async throws {
    let partial = try await Self.cutAfterFour(into: FileTree())
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.data(try #require(FileData(Data("5".utf8)))))
    #expect(await FileReceiving.resume(partial, on: host) == .failed(.badEntry))
  }

  @Test("a transfer that wasn't resumed takes no word of where to go on from")
  func fromUnasked() async throws {
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 9, name: "a"))
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.from(FileFrom(offset: 0)))
    let store = FileTree()
      .store(at: "/in")
    #expect(await FileReceiving.receive(offer, on: host, into: store) == .failed(.badEntry))
  }

  @Test("the shared Mac may refuse a copy taken up only for what that way allows, and nothing is then kept")
  func copyRefused() async throws {
    let target = FileTree()
    let kept = try await Self.cutAfterFour(.pastedFiles, into: target)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.refuse(.gone))
    #expect(await FileReceiving.resume(kept, on: host) == .refused(.gone))
    #expect(target.events.last == "discard /in")
    let other = try await Self.cutAfterFour(.pastedFiles, into: FileTree())
    let (again, receiving, _) = SideStream<FileMessage>.memoryPair()
    try await again.send(.refuse(.noRoom))
    #expect(await FileReceiving.resume(other, on: receiving) == .failed(.badEntry))
  }

  @Test("a drop's sender may never refuse it taken up")
  func dropNotRefused() async throws {
    let partial = try await Self.cutAfterFour(into: FileTree())
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.refuse(.gone))
    #expect(await FileReceiving.resume(partial, on: host) == .failed(.badEntry))
  }

  @Test("a sender resuming ends as the receiver answers, and only as its way allows")
  func firstAnswer() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(Data("abc".utf8), runs: false)])
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let drop = FileResume(offer: try Self.offer(walk))
    let copy = FileResume(
      offer: try #require(FileOffer(purpose: .pastedFiles, items: 1, bytes: 3, name: "a"))
    )
    let landing = FileLanding(outcome: .saved, name: "a")
    let cases: [(FileResume, FileMessage?, FileEnd)] = [
      (drop, .landed(landing), .landed(landing)), (drop, .refuse(.noRoom), .refused(.noRoom)),
      (drop, .refuse(.tooManyItems), .failed(.badEntry)), (drop, nil, .dropped),
      (copy, .landed(landing), .failed(.badEntry)), (copy, .refuse(.gone), .failed(.badEntry)),
    ]
    for (resume, answer, expected) in cases {
      let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
      if let answer {
        try await host.send(answer)
      }
      try await host.finish()
      let end = await FileSending.resume(
        walk,
        as: resume,
        on: viewer,
        source: source.source,
        pace: Self.pace,
        cancelling: { _ in },
        lingering: Self.never,
        progress: { _ in }
      )
      #expect(end == expected)
    }
  }

  @Test("a file whose run bit changed since it was walked is sent again from its start")
  func changedRuns() async throws {
    let bytes = Data.noise(Self.size)
    let source = FileTree(["/d": .folder, "/d/a": .file(bytes, runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let (_, received) = try await Self.cut(walk, from: source, into: target.store(at: "/in"), after: 100_000)
    let partial = try Self.partial(received)
    source.put(.file(bytes, runs: true), at: "/d/a")
    let resumed = try await Self.resume(walk, from: source, partial)
    #expect(resumed.received == .arrived(["a"]))
    #expect(resumed.written == Self.size)
  }

  @Test("a transfer cut again before its file came again keeps its place for the next resume")
  func cutTwice() async throws {
    let bytes = Data("123456789".utf8)
    let source = FileTree(["/d": .folder, "/d/a": .file(bytes, runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let first = try await Self.cutAfterFour(into: target)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    try await viewer.send(.from(FileFrom(offset: 4)))
    try await viewer.finish()
    let second = try Self.partial(await FileReceiving.resume(first, on: host))
    #expect(second.held == (0, 4) && second.written == 4)
    let resumed = try await Self.resume(walk, from: source, second)
    #expect(resumed.received == .arrived(["a"]) && resumed.written == 5)
    #expect(target.node("/in/a") == .file(bytes, runs: false))
  }

  private static func digest(_ text: String) throws -> FileDigest {
    try #require(FilePrefix.digest(of: .bytes(Data(text.utf8)), count: UInt64(text.utf8.count)))
  }
}
