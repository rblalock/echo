import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Testing

@testable import EchoViewer

// Fetches of what the other Mac offered, against a shared Mac played by hand on the other end of a link in memory.
struct FetchesTests {
  private let keys = (
    viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
    host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
  )
  private static let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2])
  private static let tree = FileTree([
    "/d": .folder, "/d/report.pdf": .file(Data("%PDF".utf8), runs: false),
    "/d/movie.mov": .file(.noise(300_000), runs: false),
  ])
  private static let wide = FileSending.Pace(piece: { FileData.longest }, sent: { _ in 0 }, wait: { _ in })
  private static let never: @Sendable () async -> Void = { try? await ManualClock.never(.seconds(1)) }

  // What the shared Mac offered of these files: number 1.
  private static func offered(_ files: [String], picture: Data? = nil) throws -> FilesOffered {
    if let picture {
      return try #require(
        FilesOffered(id: 1, purpose: .pastedPicture, items: 1, bytes: UInt64(picture.count), name: "Picture.png")
      )
    }
    let walk = FileWalk(files.map { URL(filePath: $0) }, source: tree.source)
    return try #require(
      FilesOffered(
        id: 1,
        purpose: .pastedFiles,
        items: UInt32(walk.items.count),
        bytes: walk.bytes,
        name: walk.roots.first ?? ""
      )
    )
  }

  // The shared Mac's side of a fetch: reads it, then sends what was offered as any sender does, or the picture.
  private static func send(
    _ offered: FilesOffered,
    picture: Data? = nil,
    on stream: SideStream<FileMessage>
  ) async throws -> FileEnd {
    guard case .fetch(let fetch) = try await stream.next(), fetch.id == offered.id else {
      return .dropped
    }
    let url = URL(filePath: picture == nil ? "/d/\(offered.name)" : "/Picture.png")
    let source = picture.map { FileSource.bytes($0, at: url) } ?? tree.source
    let walk = FileWalk([url], source: source)
    let offer = try #require(
      FileOffer(purpose: offered.purpose, items: offered.items, bytes: offered.bytes, name: offered.name)
    )
    let end = await FileSending.send(
      walk,
      as: offer,
      on: stream,
      source: source,
      pace: wide,
      cancelling: { _ in },
      lingering: never,
      progress: { _ in }
    )
    await stream.end()
    return end
  }

  private static func ended(_ reports: Recorder<FetchReport?>) -> FileEnd? {
    guard case .ended(let end) = reports.last??.stage else {
      return nil
    }
    return end
  }

  @Test("what arrived whole is kept, then put on the clipboard, then answered")
  func landed() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let offered = try Self.offered(["/d/report.pdf"])
    fetches.letGo(since: 7)
    fetches.offer(offered, from: session, writes: true)
    let end = try await Self.send(offered, on: try #require(await streams.next()))
    #expect(end == .landed(FileLanding(outcome: .onClipboard, name: "report.pdf")))
    #expect(fake.events.all == ["keep", "copy"])
    #expect(fake.copied.last?.files == .files([URL(filePath: "/kept/report.pdf")]))
    #expect(fake.copied.last?.since == 7)
    #expect(fake.tree.node("/in/report.pdf") == .file(Data("%PDF".utf8), runs: false))
    await eventually { Self.ended(reports) != nil }
    #expect(Self.ended(reports) == end)
    close()
    serving.cancel()
    await serving.value
  }

  // The shared Mac's side of a drag's fetch: reads it, then sends `urls` as a drag, named as the offer's first item.
  private static func send(drag: DragOffered, _ urls: [URL], on stream: SideStream<FileMessage>) async throws -> FileEnd
  {
    guard case .fetch(let fetch) = try await stream.next(), fetch.id == drag.id else {
      return .dropped
    }
    let walk = FileWalk(urls, source: tree.source)
    let name = drag.items.first?.name ?? ""
    let offer = try #require(
      FileOffer(purpose: .dragged, items: UInt32(walk.items.count), bytes: walk.bytes, name: name)
    )
    let end = await FileSending.send(
      walk,
      as: offer,
      on: stream,
      source: tree.source,
      pace: wide,
      cancelling: { _ in },
      lingering: never,
      progress: { _ in }
    )
    await stream.end()
    return end
  }

  @Test("a drag is fetched once a place takes it, handed whole to where it was dropped, and told saved there")
  func dragPlaced() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let item = try #require(DragItem(.file, named: "report.pdf"))
    let drag = try #require(DragOffered(id: 2, items: [item]))
    let delivered = Recorder<[URL]>()
    let placement = try #require(DragPlacement(folder: "Projects", first: "report.pdf", placed: 1, asked: 1))
    let delivery = DragDelivery(
      deliver: { urls in
        delivered.record(urls)
        return placement
      },
      failed: { Issue.record("a placed drag's promises failed") }
    )
    fetches.fetch(drag: drag, from: session, delivery: delivery)
    let urls = [URL(filePath: "/d/report.pdf")]
    let end = try await Self.send(drag: drag, urls, on: try #require(await streams.next()))
    #expect(end == .landed(FileLanding(outcome: .saved, name: "report.pdf")))
    #expect(delivered.all == [[URL(filePath: "/in/report.pdf")]])
    #expect(fake.events.all.isEmpty)
    await eventually { reports.last??.stage == .placed(placement) }
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a drag placed only in part tells the other Mac it wasn't saved, and says how much was placed")
  func dragPlacedInPart() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let items = [try #require(DragItem(.file, named: "report.pdf")), try #require(DragItem(.file, named: "movie.mov"))]
    let drag = try #require(DragOffered(id: 2, items: items))
    let placement = try #require(DragPlacement(folder: "Projects", first: "report.pdf", placed: 1, asked: 2))
    let delivery = DragDelivery(deliver: { _ in placement }, failed: {})
    fetches.fetch(drag: drag, from: session, delivery: delivery)
    let urls = [URL(filePath: "/d/report.pdf"), URL(filePath: "/d/movie.mov")]
    let end = try await Self.send(drag: drag, urls, on: try #require(await streams.next()))
    #expect(end == .failed(.couldntWrite))
    await eventually { reports.last??.stage == .placed(placement) }
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a drag whose items at the top aren't the ones offered is a bad entry, and its promises fail")
  func dragNotAsOffered() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: { _ in })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let first = try #require(DragItem(.file, named: "report.pdf"))
    let second = try #require(DragItem(.file, named: "notes"))
    let drag = try #require(DragOffered(id: 2, items: [first, second]))
    let failed = Recorder<Bool>()
    let delivery = DragDelivery(
      deliver: { _ in
        Issue.record("a drag not as offered was placed")
        return nil
      },
      failed: { failed.record(true) }
    )
    fetches.fetch(drag: drag, from: session, delivery: delivery)
    let urls = [URL(filePath: "/d/report.pdf"), URL(filePath: "/d/movie.mov")]
    let end = try await Self.send(drag: drag, urls, on: try #require(await streams.next()))
    #expect(end == .failed(.badEntry))
    await eventually { failed.all == [true] }
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a newer drag fails the one waiting, and so do leaving, a new session, and a session that ended")
  func dragsWaiting() async throws {
    let fake = FakeBringing()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: { _ in })
    let session = fetches.begin()
    let item = try #require(DragItem(.file, named: "report.pdf"))
    let failed = Recorder<Int>()
    func delivery(_ number: Int) -> DragDelivery {
      DragDelivery(deliver: { _ in nil }, failed: { failed.record(number) })
    }
    fetches.fetch(drag: try #require(DragOffered(id: 1, items: [item])), from: session, delivery: delivery(1))
    fetches.fetch(drag: try #require(DragOffered(id: 2, items: [item])), from: session, delivery: delivery(2))
    #expect(failed.all == [1])
    fetches.leave()
    #expect(failed.all == [1, 2])
    fetches.fetch(drag: try #require(DragOffered(id: 3, items: [item])), from: session, delivery: delivery(3))
    _ = fetches.begin()
    #expect(failed.all == [1, 2, 3])
    fetches.fetch(drag: try #require(DragOffered(id: 4, items: [item])), from: session, delivery: delivery(4))
    #expect(failed.all == [1, 2, 3, 4])
  }

  @Test("a copy made here meanwhile is left alone, and the files are shown instead")
  func copiedMeanwhile() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    fake.takes.withLock { $0 = false }
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: { _ in })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let offered = try Self.offered(["/d/report.pdf"])
    fetches.letGo(since: 7)
    fetches.offer(offered, from: session, writes: true)
    let end = try await Self.send(offered, on: try #require(await streams.next()))
    #expect(end == .landed(FileLanding(outcome: .shown, name: "report.pdf")))
    #expect(fake.events.all == ["keep", "copy", "reveal"])
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a picture is put on the clipboard as it came, and one that isn't a PNG never is")
  func picture() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: { _ in })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let png = try Self.offered([], picture: Self.png)
    fetches.letGo(since: 0)
    fetches.offer(png, from: session, writes: true)
    let landed = try await Self.send(png, picture: Self.png, on: try #require(await streams.next()))
    #expect(landed == .landed(FileLanding(outcome: .onClipboard, name: "Picture.png")))
    #expect(fake.copied.last?.files == .picture(Self.png))
    let other = Data("not a picture".utf8)
    fetches.letGo(since: 0)
    fetches.offer(try Self.offered([], picture: other), from: session, writes: true)
    let refused = try await Self.send(
      try Self.offered([], picture: other),
      picture: other,
      on: try #require(await streams.next())
    )
    #expect(refused == .failed(.badEntry))
    #expect(fake.copied.all.count == 1)
    #expect(fake.events.all == ["copy"])
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a refusal ends the fetch with nothing kept, and nothing is tried again")
  func refused() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    fetches.letGo(since: 0)
    fetches.offer(try Self.offered(["/d/report.pdf"]), from: session, writes: true)
    let stream = try #require(await streams.next())
    _ = try await stream.next()
    try await stream.send(.refuse(.locked))
    await eventually { Self.ended(reports) != nil }
    #expect(Self.ended(reports) == .refused(.locked))
    #expect(fake.events.all.isEmpty)
    await stream.end()
    close()
    serving.cancel()
    await serving.value
    let ends = reports.all.filter { if case .ended = $0?.stage { true } else { false } }
    #expect(ends.count == 1)
  }

  @Test("over the limit it waits for Bring, and a sender that stops holds it only until the person cancels")
  func bringAndCancel() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let big = try #require(FilesOffered(id: 2, purpose: .pastedFiles, items: 1, bytes: BringRule.most + 1, name: "a"))
    fetches.letGo(since: 0)
    fetches.offer(big, from: session, writes: true)
    #expect(reports.last??.stage == .asking)
    fetches.bring(since: 0)
    let stream = try #require(await streams.next())
    _ = try await stream.next()
    try await stream.send(
      .offer(try #require(FileOffer(purpose: .pastedFiles, items: 1, bytes: BringRule.most + 1, name: "a")))
    )
    #expect(try await stream.next() == .accept)
    // The sender says nothing more; the person cancels.
    fetches.cancel()
    var told: FileMessage?
    while let message = try await stream.next() {
      told = message
    }
    #expect(told == .failed(.cancelled))
    // Told, the sender ends its side, which lets the cancel finish.
    await stream.end()
    await eventually { Self.ended(reports) != nil }
    #expect(Self.ended(reports) == .failed(.cancelled))
    #expect(fake.tree.events.last == "discard /in")
    // The fetch after it goes.
    let offered = try Self.offered(["/d/report.pdf"])
    fetches.letGo(since: 0)
    fetches.offer(offered, from: session, writes: true)
    let next = try await Self.send(offered, on: try #require(await streams.next()))
    #expect(next == .landed(FileLanding(outcome: .onClipboard, name: "report.pdf")))
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a fetch under way when the link drops fails, and so does an offer still waiting to be asked")
  func linkDrops() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    fetches.letGo(since: 0)
    fetches.offer(try Self.offered(["/d/report.pdf"]), from: session, writes: true)
    let stream = try #require(await streams.next())
    _ = try await stream.next()
    close()
    await eventually { Self.ended(reports) != nil }
    #expect(Self.ended(reports) == .dropped)
    let big = try #require(FilesOffered(id: 2, purpose: .pastedFiles, items: 1, bytes: BringRule.most + 1, name: "a"))
    fetches.letGo(since: 0)
    fetches.offer(big, from: session, writes: true)
    serving.cancel()
    await serving.value
    #expect(reports.last??.stage == .ended(.dropped))
    #expect(fake.events.all.isEmpty)
  }

  @Test("leaving cancels what the person asked for, and what came by itself goes on until it has come")
  func leaving() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let offered = try Self.offered(["/d/movie.mov"])
    fetches.letGo(since: 0)
    fetches.offer(offered, from: session, writes: true)
    let stream = try #require(await streams.next())
    fetches.leave()
    async let settled: Void = fetches.settled()
    #expect(try await Self.send(offered, on: stream) == .landed(FileLanding(outcome: .onClipboard, name: "movie.mov")))
    await settled
    let big = try #require(FilesOffered(id: 2, purpose: .pastedFiles, items: 1, bytes: BringRule.most + 1, name: "a"))
    fetches.letGo(since: 0)
    fetches.offer(big, from: session, writes: true)
    fetches.bring(since: 0)
    let asked = try #require(await streams.next())
    _ = try await asked.next()
    try await asked.send(
      .offer(try #require(FileOffer(purpose: .pastedFiles, items: 1, bytes: BringRule.most + 1, name: "a")))
    )
    #expect(try await asked.next() == .accept)
    fetches.leave()
    var told: FileMessage?
    while let message = try await asked.next() {
      told = message
    }
    #expect(told == .failed(.cancelled))
    await asked.end()
    close()
    serving.cancel()
    await serving.value
  }

  @Test("an offer from a session that ended is never fetched, on the next session's link or any")
  func earlierSession() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: { _ in })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let first = fetches.begin()
    let ending = Task { await fetches.serve(viewer, as: first) }
    fetches.letGo(since: 0)
    ending.cancel()
    await ending.value
    let second = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: second) }
    let old = try #require(FilesOffered(id: 9, purpose: .pastedFiles, items: 1, bytes: 4, name: "report.pdf"))
    fetches.offer(old, from: first, writes: true)
    fetches.letGo(since: 0)
    let offered = try Self.offered(["/d/report.pdf"])
    fetches.offer(offered, from: second, writes: true)
    // The first stream opened is the second session's fetch, of its own number.
    let stream = try #require(await streams.next())
    #expect(try await Self.send(offered, on: stream) == .landed(FileLanding(outcome: .onClipboard, name: "report.pdf")))
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a cancel before the other Mac answers tells it at once, and one that never answers is given 5 s")
  func noAnswer() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let clock = ManualClock()
    let pause: @Sendable (Duration) async throws -> Void = { try await clock.sleep(for: $0) }
    let fetches = Fetches(bringing: fake.bringing, pause: pause, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let offered = try Self.offered(["/d/report.pdf"])
    fetches.letGo(since: 0)
    fetches.offer(offered, from: session, writes: true)
    let cancelled = try #require(await streams.next())
    _ = try await cancelled.next()
    fetches.cancel()
    #expect(try await cancelled.next() == .failed(.cancelled))
    // Told, the other Mac ends its side, which lets the cancel finish.
    await cancelled.end()
    await eventually { Self.ended(reports) != nil }
    #expect(Self.ended(reports) == .failed(.cancelled))
    fetches.letGo(since: 0)
    fetches.offer(offered, from: session, writes: true)
    let silent = try #require(await streams.next())
    _ = try await silent.next()
    await eventually { clock.sleeping == 1 }
    clock.advance(by: .seconds(5))
    await eventually { reports.all.count == 4 }
    #expect(Self.ended(reports) == .notOpened)
    await silent.end()
    close()
    serving.cancel()
    await serving.value
  }

  @Test("an offer to ask about while a fetch is under way is left, so its card never takes the fetch's place")
  func askDuringFetch() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    let offered = try Self.offered(["/d/report.pdf"])
    fetches.letGo(since: 0)
    fetches.offer(offered, from: session, writes: true)
    let stream = try #require(await streams.next())
    _ = try await stream.next()
    let big = try #require(FilesOffered(id: 2, purpose: .pastedFiles, items: 1, bytes: BringRule.most + 1, name: "a"))
    fetches.letGo(since: 0)
    fetches.offer(big, from: session, writes: true)
    #expect(!reports.all.contains { $0?.stage == .asking })
    await stream.end()
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a fetch the link cut waits for the connection, and goes on from where it stopped on the next session")
  func resumedNext() async throws {
    let fake = FakeBringing()
    let reports = Recorder<FetchReport?>()
    let fetches = Fetches(bringing: fake.bringing, pause: ManualClock.never, elapsed: { .zero }, report: reports.record)
    let offered = try Self.offered(["/d/movie.mov"])
    let walk = FileWalk([URL(filePath: "/d/movie.mov")], source: Self.tree.source)
    let offer = try #require(
      FileOffer(purpose: offered.purpose, items: offered.items, bytes: offered.bytes, name: offered.name)
    )
    let item = try #require(walk.items.first)
    let entry = item.entry
    let file = try #require(item.source.flatMap(Self.tree.source.open))
    let bytes = try #require(file.read(100_000))
    // The first session: the shared Mac sends part of the file, then the link drops.
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let session = fetches.begin()
    let serving = Task { await fetches.serve(viewer, as: session) }
    fetches.letGo(since: 0)
    fetches.offer(offered, from: session, writes: true)
    let stream = try #require(await streams.next())
    _ = try await stream.next()
    try await stream.send(.offer(offer))
    #expect(try await stream.next() == .accept)
    try await stream.send(.entry(entry))
    try await stream.send(.data(try #require(FileData(bytes.prefix(FileData.longest)))))
    try await stream.send(.data(try #require(FileData(bytes.dropFirst(FileData.longest)))))
    await eventually {
      if case .getting(let taken, _) = reports.last??.stage { taken == 100_000 } else { false }
    }
    close()
    serving.cancel()
    await serving.value
    guard case .paused(let taken, _) = reports.last??.stage else {
      Issue.record("not waiting for the connection: \(String(describing: reports.last))")
      return
    }
    #expect(taken == 100_000)
    // The next session: the viewer takes it up, and the shared Mac goes on from where it stood.
    let (next, nextHost, closeNext) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var nextStreams = nextHost.fileStreams()
      .makeAsyncIterator()
    let nextSession = fetches.begin()
    let nextServing = Task { await fetches.serve(next, as: nextSession) }
    let resuming = try #require(await nextStreams.next())
    let resume = FileResume(offer: offer)
    #expect(try await resuming.next() == .resume(resume))
    let end = await FileSending.resume(
      walk,
      as: resume,
      on: resuming,
      source: Self.tree.source,
      pace: Self.wide,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _ in }
    )
    await resuming.end()
    #expect(end == .landed(FileLanding(outcome: .onClipboard, name: "movie.mov")))
    #expect(fake.tree.events.contains("reopen /in/movie.mov at 100000"))
    closeNext()
    nextServing.cancel()
    await nextServing.value
  }
}
