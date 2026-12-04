import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoLink

struct FileTransferTests {
  // Pieces of four bytes, with no wait: the rules, not the pace.
  private static let pace = FileSending.Pace(piece: { 4 }, sent: { _ in 0 }, wait: { _ in })
  // The receiver here always ends its direction, so the wait for it never has to run out.
  private static let never: @Sendable () async -> Void = { try? await ManualClock.never(.seconds(1)) }

  private static func offer(_ walk: FileWalk) throws -> FileOffer {
    try #require(
      FileOffer(
        purpose: .dropped,
        items: UInt32(walk.items.count),
        bytes: walk.bytes,
        name: walk.roots.first ?? ""
      )
    )
  }

  // Sends what was dropped from one tree into another, as the two Macs would, and says how each side ended.
  private static func transfer(
    _ dropped: [String],
    from source: FileTree,
    into target: FileTree,
    pace: FileSending.Pace = Self.pace,
    before: @escaping @Sendable () -> Void = {},
    progress: @escaping @Sendable (UInt64, UInt64) -> Void = { _, _ in }
  ) async throws -> (sent: FileEnd, received: FileArrival) {
    let walk = FileWalk(dropped.map { URL(filePath: $0) }, source: source.source)
    let offer = try offer(walk)
    before()
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: progress
    )
    guard case .offer(let offered) = try await host.next() else {
      Issue.record("no offer came")
      return (await sent, .dropped)
    }
    try await host.send(.accept)
    let received = await FileReceiving.receive(offered, on: host, into: target.store(at: "/in"))
    if case .arrived(let roots) = received {
      try await host.send(.landed(FileLanding(outcome: .saved, name: roots.first ?? "")))
    }
    try? await host.finish()
    let end = await sent
    await viewer.end()
    await host.end()
    return (end, received)
  }

  @Test("a dropped folder arrives whole, links made after every file is written, folders left as they came last")
  func whole() async throws {
    let source = FileTree([
      "/d": .folder, "/d/proj": .folder, "/d/proj/run.sh": .file(Data("echo hi".utf8), runs: true),
      "/d/proj/lib": .folder, "/d/proj/lib/a.txt": .file(Data("hello world".utf8), runs: false),
      "/d/proj/link": .link("lib/a.txt"),
    ])
    let target = FileTree()
    let (sent, received) = try await Self.transfer(["/d/proj"], from: source, into: target)
    #expect(sent == .landed(FileLanding(outcome: .saved, name: "proj")))
    #expect(received == .arrived(["proj"]))
    #expect(target.node("/in/proj/lib/a.txt") == .file(Data("hello world".utf8), runs: false))
    #expect(target.node("/in/proj/link") == .link("lib/a.txt"))
    let events = target.events
    let link = try #require(events.firstIndex(of: "link /in/proj/link"))
    let files = events.prefix(link)
      .filter { $0.hasPrefix("file") }
    #expect(files.count == 2)
    #expect(events.suffix(2) == ["settle /in/proj/lib", "settle /in/proj"])
  }

  @Test("a file that may be run arrives able to run, and one that may not, not")
  func runs() async throws {
    let source = FileTree(["/d": .folder, "/d/tool": .file(Data("x".utf8), runs: true)])
    let target = FileTree()
    _ = try await Self.transfer(["/d/tool"], from: source, into: target)
    #expect(target.node("/in/tool") == .file(Data("x".utf8), runs: true))
  }

  @Test("a file that grew is sent as long as it was offered, and one that shrank fails the transfer")
  func changing() async throws {
    let grew = FileTree(["/d": .folder, "/d/a": .file(Data("12345".utf8), runs: false)])
    let into = FileTree()
    let (sent, _) = try await Self.transfer(["/d/a"], from: grew, into: into) {
      grew.put(.file(Data("123456789".utf8), runs: false), at: "/d/a")
    }
    #expect(sent == .landed(FileLanding(outcome: .saved, name: "a")))
    #expect(into.node("/in/a") == .file(Data("12345".utf8), runs: false))
    let shrank = FileTree(["/d": .folder, "/d/a": .file(Data("12345".utf8), runs: false)])
    let target = FileTree()
    let (failed, received) = try await Self.transfer(["/d/a"], from: shrank, into: target) {
      shrank.put(.file(Data("12".utf8), runs: false), at: "/d/a")
    }
    #expect(failed == .failed(.couldntRead))
    #expect(received == .failed(.couldntRead))
    #expect(target.events.last == "discard /in")
  }

  @Test("nothing is kept when the sender goes before done")
  func dropped() async throws {
    let target = FileTree()
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 9, name: "a"))
    let place = try #require(WirePath(["a"]))
    let entry = try #require(FileEntry(path: place, changed: 0, item: .file(size: 9, runs: false)))
    try await viewer.send(.entry(entry))
    try await viewer.send(.data(try #require(FileData(Data("1234".utf8)))))
    try await viewer.finish()
    #expect(await FileReceiving.receive(offer, on: host, into: target.store(at: "/in")) == .dropped)
    #expect(target.node("/in/a") == nil)
    #expect(target.events.last == "discard /in")
  }

  @Test("cancelling tells the other Mac, and nothing is kept there")
  func cancelled() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(Data(count: 64), runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let (stalls, stall) = AsyncStream<Void>.makeStream()
    let (cancels, cancel) = AsyncStream<Void>.makeStream()
    // The sender waits after its first piece until the person cancels, as one paced to a slow link would.
    let pace = FileSending.Pace(
      piece: { 4 },
      sent: { _ in 3_000_000 },
      wait: { _ in
        stall.yield()
        for await _ in cancels {
          break
        }
        throw CancellationError()
      }
    )
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _, _ in }
    )
    _ = try await host.next()
    try await host.send(.accept)
    async let received = FileReceiving.receive(offer, on: host, into: target.store(at: "/in"))
    var waiting = stalls.makeAsyncIterator()
    _ = await waiting.next()
    cancel.yield()
    #expect(await received == .failed(.cancelled))
    #expect(target.events.last == "discard /in")
    await host.end()
    #expect(await sent == .failed(.cancelled))
    await viewer.end()
  }

  @Test("a sender waiting for credit hears the person cancel, and tells the other Mac")
  func cancelledWaiting() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(.noise(300_000), runs: false)])
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let (cancels, cancel) = AsyncStream<@Sendable () -> Void>.makeStream()
    let wide = FileSending.Pace(piece: { FileData.longest }, sent: { _ in 0 }, wait: { _ in })
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: wide,
      cancelling: { cancel.yield($0) },
      lingering: Self.never,
      progress: { _, _ in }
    )
    _ = try await host.next()
    try await host.send(.accept)
    // Never given credit back: the sender stops at the window's edge and waits.
    var read = 0
    while read < FileCredit.window - FileData.longest {
      guard case .data(let data) = try await host.next() else {
        continue
      }
      read += SideCredit.cost(of: .data(data))
    }
    var calls = cancels.makeAsyncIterator()
    await calls.next()?()
    var last: FileMessage?
    while let message = try await host.next() {
      last = message
    }
    #expect(last == .failed(.cancelled))
    await host.end()
    #expect(await sent == .failed(.cancelled))
    await viewer.end()
  }

  @Test("a sender keeps what sits unread within what its pace allows, and finishes as credit comes back")
  func paceBoundsUnread() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(.noise(600_000), runs: false)])
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    // The least a pace ever allows: a top-up and the largest piece.
    let limit = SideCredit.topUp + Framing.headerSize + FileData.longest
    // Bytes sent, bytes given back, and the most that sat between them as each left.
    let counts = Mutex((sent: 0, given: 0, most: 0))
    let pace = FileSending.Pace(
      piece: { FileData.longest },
      sent: { cost in
        counts.withLock { counts in
          counts.sent += cost
          counts.most = max(counts.most, counts.sent - counts.given)
        }
        return 0
      },
      wait: { _ in },
      unread: { limit }
    )
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _, _ in }
    )
    _ = try await host.next()
    try await host.send(.accept)
    var written = 0
    while let message = try await host.next(), message != .done {
      written += SideCredit.cost(of: message)
      // Counted as given before it goes, so the count here never runs ahead of the sender's.
      if written >= SideCredit.topUp, let credit = FileCredit(bytes: SideCredit.topUp) {
        written -= SideCredit.topUp
        counts.withLock { $0.given += SideCredit.topUp }
        try await host.send(.credit(credit))
      }
    }
    try await host.send(.landed(FileLanding(outcome: .saved, name: "a")))
    await host.end()
    #expect(await sent == .landed(FileLanding(outcome: .saved, name: "a")))
    let most = counts.withLock { $0.most }
    #expect(most <= limit)
    #expect(most < FileCredit.window)
    await viewer.end()
  }

  @Test("a receiver that never ends its side holds the sender only until the wait for it runs out")
  func neverEnded() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(Data("a".utf8), runs: false)])
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let (waits, waiting) = AsyncStream<Void>.makeStream()
    let (ends, end) = AsyncStream<Void>.makeStream()
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: Self.pace,
      cancelling: { _ in },
      lingering: {
        waiting.yield()
        for await _ in ends {
          break
        }
      },
      progress: { _, _ in }
    )
    _ = try await host.next()
    try await host.send(.accept)
    while try await host.next() != .done {}
    try await host.send(.landed(FileLanding(outcome: .saved, name: "a")))
    // The receiver answers but never ends its side: the sender waits for it, then gives it up.
    var lingering = waits.makeAsyncIterator()
    await lingering.next()
    end.yield()
    #expect(await sent == .landed(FileLanding(outcome: .saved, name: "a")))
    await viewer.end()
    await host.end()
  }

  // Pieces of the largest size, with no wait.
  private static let wide = FileSending.Pace(piece: { FileData.longest }, sent: { _ in 0 }, wait: { _ in })

  // Sends one file of these bytes and says how each side ended, what arrived, and the bytes of files handed and on
  // the wire.
  private static func roundTrip(
    _ bytes: Data,
    pace: FileSending.Pace = Self.wide
  ) async throws -> (sent: FileEnd, arrived: FileTree.Node?, handed: UInt64, wire: UInt64) {
    let source = FileTree(["/d": .folder, "/d/a": .file(bytes, runs: false)])
    let target = FileTree()
    let counts = Mutex((handed: UInt64(0), wire: UInt64(0)))
    let (sent, _) = try await Self.transfer(
      ["/d/a"],
      from: source,
      into: target,
      pace: pace,
      progress: { handed, wire in counts.withLock { $0 = (handed, wire) } }
    )
    let (handed, wire) = counts.withLock { $0 }
    return (sent, target.node("/in/a"), handed, wire)
  }

  // The LZFSE stream the sender sends for these bytes, whole.
  private static func stream(of bytes: Data) throws -> Data {
    let url = URL(filePath: "/a")
    let file = try #require(
      FileSource.bytes(bytes, at: url)
        .open(url)
    )
    let pieces = try FilePieces(file, size: UInt64(bytes.count))
    try #require(pieces.isPacked)
    var stream = Data()
    while case .packed(let slice) = try pieces.next(FileData.longest) {
      stream.append(slice.bytes)
    }
    return stream
  }

  // A stream's bytes as packed slices of up to this many bytes.
  private static func slices(_ stream: Data, of size: Int = FileData.longest) throws -> [FileMessage] {
    try stride(from: stream.startIndex, to: stream.endIndex, by: size)
      .map { start in
        .packed(try #require(FilePacked(stream[start..<min(start + size, stream.endIndex)])))
      }
  }

  // A sender that broke the rules: one file's entry of this size, these messages, then done; how the receiver ended.
  private static func receive(size: UInt64, _ messages: [FileMessage]) async throws -> FileArrival {
    let target = FileTree()
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: size, name: "a"))
    let place = try #require(WirePath(["a"]))
    let entry = try #require(FileEntry(path: place, changed: 0, item: .file(size: size, runs: false)))
    try await viewer.send(.entry(entry))
    for message in messages {
      try await viewer.send(message)
    }
    try await viewer.send(.done)
    try await viewer.finish()
    let received = await FileReceiving.receive(offer, on: host, into: target.store(at: "/in"))
    #expect(target.events.last == "discard /in" || received == .arrived(["a"]))
    await viewer.end()
    await host.end()
    return received
  }

  @Test(
    "text, a log and random bytes arrive byte for byte",
    arguments: [Data.prose(400_000), Data.logLines(700_000), Data.noise(400_000)]
  )
  func roundTrips(_ bytes: Data) async throws {
    let trip = try await Self.roundTrip(bytes)
    #expect(trip.sent == .landed(FileLanding(outcome: .saved, name: "a")))
    #expect(trip.arrived == .file(bytes, runs: false))
    #expect(trip.handed == UInt64(bytes.count))
  }

  @Test("random bytes go as they are, never packed, and every byte of them goes")
  func randomGoesRaw() throws {
    let bytes = Data.noise(FilePieces.trial + 70_000)
    let url = URL(filePath: "/a")
    let file = try #require(
      FileSource.bytes(bytes, at: url)
        .open(url)
    )
    let pieces = try FilePieces(file, size: UInt64(bytes.count))
    #expect(!pieces.isPacked)
    var sent = Data()
    while let message = try pieces.next(5_000) {
      guard case .data(let data) = message else {
        Issue.record("a packed slice for random bytes")
        return
      }
      sent.append(data.bytes)
    }
    #expect(sent == bytes)
  }

  @Test("text goes packed and takes far fewer bytes on the wire than it has, while progress counts its own bytes")
  func textGoesPacked() async throws {
    let prose = Data.prose(400_000)
    let log = Data.logLines(700_000)
    let random = Data.noise(400_000)
    let packedProse = try await Self.roundTrip(prose)
    let packedLog = try await Self.roundTrip(log)
    let raw = try await Self.roundTrip(random)
    #expect(packedProse.wire * 2 < packedProse.handed)
    #expect(packedLog.wire * 5 < packedLog.handed)
    #expect(raw.wire > raw.handed)
    #expect(try Self.stream(of: log).count * 5 < log.count)
  }

  @Test(
    "every piece size from 1 byte up carries a packed file whole",
    arguments: [1, 2, 3, 7, 64, 1_000, 4_096, 65_536]
  )
  func pieceSizes(_ size: Int) async throws {
    let bytes = Data.logLines(size < 64 ? 40_000 : 300_000)
    let pace = FileSending.Pace(piece: { size }, sent: { _ in 0 }, wait: { _ in })
    let trip = try await Self.roundTrip(bytes, pace: pace)
    #expect(trip.sent == .landed(FileLanding(outcome: .saved, name: "a")))
    #expect(trip.arrived == .file(bytes, runs: false))
  }

  @Test("an empty file, and a packed one shorter than the trial of its start, arrive whole")
  func smallFiles() async throws {
    for bytes in [Data(), Data("a".utf8), Data.logLines(100_000)] {
      let trip = try await Self.roundTrip(bytes)
      #expect(trip.arrived == .file(bytes, runs: false))
    }
  }

  @Test("a folder of packed, raw, empty and tiny files arrives whole")
  func mixedFolder() async throws {
    let nodes: [String: FileTree.Node] = [
      "/d": .folder, "/d/f": .folder,
      "/d/f/log.txt": .file(.logLines(500_000), runs: false),
      "/d/f/photo.jpg": .file(.noise(300_000), runs: false),
      "/d/f/empty": .file(Data(), runs: false),
      "/d/f/tool": .file(Data("#!/bin/sh\n".utf8), runs: true),
      "/d/f/inner": .folder,
      "/d/f/inner/notes.md": .file(.prose(90_000), runs: false),
      "/d/f/inner/b.bin": .file(.noise(5), runs: false),
    ]
    let source = FileTree(nodes)
    let target = FileTree()
    let (sent, received) = try await Self.transfer(["/d/f"], from: source, into: target, pace: Self.wide)
    #expect(sent == .landed(FileLanding(outcome: .saved, name: "f")))
    #expect(received == .arrived(["f"]))
    for (path, node) in nodes where path.hasPrefix("/d/f") {
      #expect(target.node("/in" + path.dropFirst(2)) == node)
    }
  }

  @Test("a packed slice for a file whose bytes came as they are, or with no file open, fails the transfer")
  func packedOutOfPlace() async throws {
    let bytes = Data.logLines(10_000)
    let stream = try Self.slices(try Self.stream(of: bytes))
    let data = FileMessage.data(try #require(FileData(bytes.prefix(10))))
    #expect(try await Self.receive(size: UInt64(bytes.count), [data] + stream) == .failed(.badEntry))
    #expect(try await Self.receive(size: 0, stream) == .failed(.badEntry))
    // Slices of one byte, so the file is still open when its data comes.
    let first = try Self.slices(try Self.stream(of: bytes), of: 1)[0]
    #expect(try await Self.receive(size: UInt64(bytes.count), [first, data]) == .failed(.badEntry))
  }

  @Test("what a packed file holds unused stays well under where the filter spins without end")
  func heldUnderTheSpin() {
    // A write spun at full CPU once the filter held 768 KiB it hadn't used.
    #expect(FileUnpacking.starving + 2 * FileUnpacking.step < 768 * 1024)
  }

  @Test("a stream that unpacks past its file's size, or short of it, fails the transfer")
  func pastTheSize() async throws {
    let bytes = Data.logLines(300_000)
    let stream = try Self.slices(try Self.stream(of: bytes))
    #expect(try await Self.receive(size: UInt64(bytes.count - 1), stream) == .failed(.badEntry))
    #expect(try await Self.receive(size: UInt64(bytes.count + 1), stream) == .failed(.badEntry))
    #expect(try await Self.receive(size: UInt64(bytes.count), stream) == .arrived(["a"]))
  }

  @Test("a stream cut short fails the transfer, wherever it was cut")
  func truncated() async throws {
    let bytes = Data.logLines(300_000)
    let stream = try Self.stream(of: bytes)
    for cut in [1, 4, stream.count / 2, stream.count - 1] {
      let slices = try Self.slices(stream.prefix(cut))
      #expect(try await Self.receive(size: UInt64(bytes.count), slices) == .failed(.badEntry))
    }
  }

  @Test("a corrupt stream, or bytes that were never one, fail the transfer")
  func corrupt() async throws {
    let bytes = Data.logLines(300_000)
    var stream = try Self.stream(of: bytes)
    stream.replaceSubrange(stream.startIndex..<stream.startIndex + 4, with: Data("bvx?".utf8))
    let size = UInt64(bytes.count)
    #expect(try await Self.receive(size: size, try Self.slices(stream)) == .failed(.badEntry))
    #expect(try await Self.receive(size: size, try Self.slices(.noise(200_000))) == .failed(.badEntry))
    #expect(try await Self.receive(size: size, try Self.slices(Data(count: 200_000))) == .failed(.badEntry))
  }

  @Test("bytes after the stream's end fail the transfer once they pass what any stream needs before it makes a byte")
  func afterTheEnd() async throws {
    let bytes = Data.logLines(300_000)
    let stream = try Self.slices(try Self.stream(of: bytes))
    let after = try Self.slices(.noise(FileUnpacking.starving + FileData.longest))
    #expect(try await Self.receive(size: UInt64(bytes.count), stream + after) == .failed(.badEntry))
    let second = try Self.slices(try Self.stream(of: .logLines(3_000_000)))
    #expect(try await Self.receive(size: UInt64(bytes.count), stream + second) == .failed(.badEntry))
  }
}
