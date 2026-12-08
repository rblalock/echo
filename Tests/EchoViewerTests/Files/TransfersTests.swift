import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Testing

@testable import EchoViewer

struct TransfersTests {
  private let keys = (
    viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
    host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
  )

  private static func tree() -> FileTree {
    FileTree([
      "/d": .folder, "/d/a.txt": .file(.noise(300_000), runs: false),
      "/d/b.txt": .file(Data("b".utf8), runs: false),
    ])
  }

  // Takes one transfer on the shared Mac's end: accepts it, gives credit back as it reads, and says it was saved, or
  // what else became of it, once `before` returns.
  private static func land(
    _ stream: SideStream<FileMessage>,
    credit: Bool = true,
    as outcome: FileOutcome = .saved,
    before: () async -> Void = {}
  ) async throws -> FileOffer? {
    guard case .offer(let offer) = try await stream.next() else {
      return nil
    }
    try await stream.send(.accept)
    var ledger = SideCredit()
    while let message = try await stream.next() {
      if case .done = message {
        await before()
        try await stream.send(.landed(FileLanding(outcome: outcome, name: offer.name)))
        break
      }
      _ = ledger.add(SideCredit.cost(of: message))
      if credit, let more = ledger.wrote(SideCredit.cost(of: message)) {
        try await stream.send(.credit(more))
      }
    }
    try await stream.finish()
    await stream.end()
    return offer
  }

  @Test("a second drop waits its turn, and the first says one more is after it")
  func secondWaits() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt")], x: 1, y: 2))
    let first = try #require(await streams.next())
    transfers.add(FileDrop(files: [URL(filePath: "/d/b.txt")], x: 3, y: 4))
    #expect(try await Self.land(first)?.name == "a.txt")
    let second = try #require(await streams.next())
    #expect(try await Self.land(second)?.name == "b.txt")
    await eventually { reports.all.filter { if case .ended = $0.stage { true } else { false } }.count == 2 }
    #expect(reports.all.contains { $0.name == "a.txt" && $0.waiting == 1 })
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a file that can't be read once offered is named by what was dropped that holds it, not by the first")
  func unreadableNamed() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let tree = Self.tree()
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: tree.source, pause: { _ in }, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt"), URL(filePath: "/d/b.txt")], x: 1, y: 2))
    let stream = try #require(await streams.next())
    // Emptied after it was offered, so its byte can't be read.
    tree.put(.file(Data(), runs: false), at: "/d/b.txt")
    _ = try await Self.land(stream)
    await eventually { reports.all.contains { $0.stage == .ended(.failed(.couldntRead)) } }
    #expect(reports.all.last { $0.stage == .ended(.failed(.couldntRead)) }?.name == "b.txt")
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a drop missing items an app never handed over says so as it ends")
  func missedReported() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt")], x: 1, y: 2, missed: 2))
    _ = try await Self.land(try #require(await streams.next()))
    await eventually { reports.all.contains { if case .ended = $0.stage { $0.missed == 2 } else { false } } }
    close()
    serving.cancel()
    await serving.value
  }

  @Test("progress is the bytes handed to the link over the bytes offered, reported a whole percent at a time")
  func progress() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt")], x: 1, y: 2))
    _ = try await Self.land(try #require(await streams.next()))
    await eventually { if case .ended = reports.last?.stage { true } else { false } }
    let sent = reports.all.compactMap { report -> UInt64? in
      guard case .sending(let sent, let total) = report.stage, total == 300_000 else {
        return nil
      }
      return sent
    }
    #expect(sent.first == 0)
    #expect(sent.last == 300_000)
    #expect(sent == sent.sorted())
    #expect(reports.last?.stage == .ended(.landed(FileLanding(outcome: .saved, name: "a.txt"))))
    close()
    serving.cancel()
    await serving.value
  }

  @Test("cancelling tells the other Mac and ends the transfer; the next drop still goes")
  func cancelling() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    // The sender's wait for the shared Mac to end its side never runs out: given up at once, the stream would close
    // before the shared Mac's end here reads the cancel.
    let pause: @Sendable (Duration) async throws -> Void = { duration in
      if duration >= .seconds(1) {
        try await ManualClock.never(duration)
      }
    }
    let transfers = Transfers(source: Self.tree().source, pause: pause, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt")], x: 1, y: 2))
    transfers.add(FileDrop(files: [URL(filePath: "/d/b.txt")], x: 1, y: 2))
    let first = try #require(await streams.next())
    _ = try await first.next()
    try await first.send(.accept)
    // No credit comes back: the sender waits at the edge of what its pace lets sit unread, as behind a stalled Mac.
    // With no probe heard the pace stays where it starts, and once less than a piece is left below the edge, the
    // sender has sent all it may.
    let pace = SidePace()
    var read = 0
    while read <= pace.unread - (Framing.headerSize + pace.piece) {
      if let message = try await first.next() {
        read += SideCredit.cost(of: message)
      }
    }
    transfers.cancel()
    var last: FileMessage?
    while let message = try await first.next() {
      last = message
    }
    #expect(last == .failed(.cancelled))
    await first.end()
    await eventually { reports.all.contains { $0.stage == .ended(.failed(.cancelled)) } }
    #expect(try await Self.land(try #require(await streams.next()))?.name == "b.txt")
    close()
    serving.cancel()
    await serving.value
  }

  // How each transfer that ended ended, by its name.
  private static func ended(_ reports: Recorder<TransferReport>) -> [String: FileEnd] {
    var ended: [String: FileEnd] = [:]
    for report in reports.all {
      if case .ended(let end) = report.stage {
        ended[report.name] = end
      }
    }
    return ended
  }

  // Serves a.txt, cut once the shared Mac has written some of it, with b.txt waiting behind: what the shared Mac kept.
  private func cutFirst(
    _ transfers: Transfers,
    finished: @escaping @Sendable (String) -> Void = { _ in }
  ) async throws -> PartialArrival {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt")], x: 1, y: 2) { finished("a.txt") })
    transfers.add(FileDrop(files: [URL(filePath: "/d/b.txt")], x: 1, y: 2) { finished("b.txt") })
    let first = try #require(await streams.next())
    guard case .offer(let offer) = try await first.next() else {
      Issue.record("no offer came")
      throw CancellationError()
    }
    try await first.send(.accept)
    var store = FileTree()
      .store(at: "/in")
    let file = store.file
    store.file = { path in
      file(path)
        .map { opened in
          FileWrite(
            write: { bytes in
              defer { close() }
              return opened.write(bytes)
            },
            close: opened.close
          )
        }
    }
    let arrival = await FileReceiving.receive(offer, on: first, into: store)
    serving.cancel()
    await serving.value
    guard case .cut(let partial) = arrival else {
      Issue.record("not cut: \(arrival)")
      throw CancellationError()
    }
    return partial
  }

  @Test("a drop the link cuts waits for the connection with those behind it, and they end only once the visit is over")
  func linkDrops() async throws {
    let reports = Recorder<TransferReport>()
    let finished = Recorder<String>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    _ = try await cutFirst(transfers) { finished.record($0) }
    #expect(Self.ended(reports).isEmpty && finished.all.isEmpty)
    guard case .paused = reports.last?.stage else {
      Issue.record("not waiting for the connection: \(String(describing: reports.last))")
      return
    }
    transfers.close()
    #expect(Self.ended(reports) == ["a.txt": .dropped, "b.txt": .dropped])
    #expect(finished.all.sorted() == ["a.txt", "b.txt"])
  }

  @Test("a session ending while a drop waits at the pace keeps it to be taken up, not cancelled")
  func endedAtThePace() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let (waits, wait) = AsyncStream<Void>.makeStream()
    // Waits as the clock's sleep does: until the task is cancelled, which throws.
    let pause: @Sendable (Duration) async throws -> Void = { _ in
      wait.yield()
      try await ManualClock.never(.seconds(1))
    }
    let transfers = Transfers(source: Self.tree().source, pause: pause, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/a.txt")], x: 1, y: 2))
    let stream = try #require(await streams.next())
    _ = try await stream.next()
    try await stream.send(.accept)
    for await _ in waits {
      break
    }
    serving.cancel()
    await serving.value
    #expect(Self.ended(reports).isEmpty)
    guard case .paused = reports.last?.stage else {
      Issue.record("not waiting for the connection: \(String(describing: reports.last))")
      return
    }
    close()
  }

  @Test("a paste made while no session serves fails at once, as it would land late")
  func pastesFail() async throws {
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    _ = await transfers.paste([URL(filePath: "/d/b.txt")])
    #expect(Self.ended(reports) == ["b.txt": .dropped])
  }

  @Test("a drop the session ended before the other Mac took it goes again from the start on the next")
  func notTakenAgain() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    transfers.add(FileDrop(files: [URL(filePath: "/d/b.txt")], x: 1, y: 2))
    let first = try #require(await streams.next())
    _ = try await first.next()
    close()
    serving.cancel()
    await serving.value
    let (next, nextHost, closeNext) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var nextStreams = nextHost.fileStreams()
      .makeAsyncIterator()
    let nextServing = Task { await transfers.serve(next) }
    let again = try await Self.land(try #require(await nextStreams.next()))
    #expect(again?.name == "b.txt")
    closeNext()
    nextServing.cancel()
    await nextServing.value
  }

  @Test("a drop the link cut goes on from where it stopped on the next session, and its bar never moves back")
  func resumedNext() async throws {
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    let partial = try await cutFirst(transfers)
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    let resuming = try #require(await streams.next())
    #expect(try await resuming.next() == .resume(FileResume(offer: partial.offer)))
    let arrival = await FileReceiving.resume(partial, on: resuming)
    #expect(arrival == .arrived(["a.txt"]))
    try await resuming.send(.landed(FileLanding(outcome: .saved, name: "a.txt")))
    try await resuming.finish()
    await resuming.end()
    _ = try await Self.land(try #require(await streams.next()))
    await eventually { Self.ended(reports).count == 2 }
    let saved: (String) -> FileEnd = { .landed(FileLanding(outcome: .saved, name: $0)) }
    #expect(Self.ended(reports) == ["a.txt": saved("a.txt"), "b.txt": saved("b.txt")])
    let sent = reports.all
      .filter { $0.name == "a.txt" }
      .compactMap { report -> UInt64? in
        switch report.stage {
        case .sending(let sent, _), .paused(let sent, _): sent
        case .reading, .ended: nil
        }
      }
    #expect(sent == sent.sorted())
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a drop the other Mac no longer holds goes again from the start")
  func notHeld() async throws {
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    _ = try await cutFirst(transfers)
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    let resuming = try #require(await streams.next())
    _ = try await resuming.next()
    try await resuming.send(.refuse(.gone))
    try await resuming.finish()
    await resuming.end()
    let again = try await Self.land(try #require(await streams.next()))
    #expect(again?.name == "a.txt")
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a drop waiting for the connection can be cancelled, and the other Mac is told once it is back")
  func cancelledWaiting() async throws {
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: { _ in }, report: { reports.record($0) })
    let partial = try await cutFirst(transfers)
    transfers.cancel()
    #expect(Self.ended(reports) == ["a.txt": .failed(.cancelled)])
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    let told = try #require(await streams.next())
    #expect(try await told.next() == .resume(FileResume(offer: partial.offer)))
    #expect(try await told.next() == .failed(.cancelled))
    try await told.finish()
    await told.end()
    _ = try await Self.land(try #require(await streams.next()))
    close()
    serving.cancel()
    await serving.value
  }

  // Waits between pieces at once, and for a paste's patience on `clock`, which the test moves.
  private static func pause(on clock: ManualClock) -> @Sendable (Duration) async throws -> Void {
    { duration in
      if duration == PasteHold.patience {
        try await clock.sleep(for: duration)
      }
    }
  }

  @Test("a paste goes as a paste of a picture, read from memory, and its ⌘V follows it onto the clipboard in time")
  func pasteInTime() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let transfers = Transfers(source: Self.tree().source, pause: Self.pause(on: ManualClock())) { reports.record($0) }
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    async let step = transfers.paste(picture: Data("png".utf8), named: "Picture.png")
    let offer = try await Self.land(try #require(await streams.next()), as: .onClipboard)
    #expect(offer?.purpose == .pastedPicture && offer?.bytes == 3)
    #expect(await step == .paste)
    await eventually { if case .ended = reports.last?.stage { true } else { false } }
    let before = reports.all.dropLast()
    #expect(before.allSatisfy { $0.hold?.isHolding == true })
    #expect(reports.last?.hold?.step == .paste)
    close()
    serving.cancel()
    await serving.value
  }

  @Test("a paste whose patience runs out lets its input go, shows from then, and lands as late")
  func pasteLate() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let reports = Recorder<TransferReport>()
    let clock = ManualClock()
    let transfers = Transfers(source: Self.tree().source, pause: Self.pause(on: clock)) { reports.record($0) }
    var streams = host.fileStreams()
      .makeAsyncIterator()
    let serving = Task { await transfers.serve(viewer) }
    let step = Task { await transfers.paste([URL(filePath: "/d/b.txt")]) }
    let offer = try await Self.land(try #require(await streams.next()), as: .onClipboard) {
      await eventually { clock.sleeping == 1 }
      clock.advance(by: PasteHold.patience)
      #expect(await step.value == .late)
    }
    #expect(offer?.purpose == .pastedFiles)
    await eventually { if case .ended = reports.last?.stage { true } else { false } }
    let going = reports.all.filter { report in
      if case .ended = report.stage { false } else { report.hold?.isLate == true }
    }
    #expect(!going.isEmpty)
    #expect(reports.last?.hold?.isLate == true)
    close()
    serving.cancel()
    await serving.value
  }
}
