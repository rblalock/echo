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
    progress: @escaping @Sendable (UInt64) -> Void = { _ in },
    taken: @escaping @Sendable (UInt64) -> Void = { _ in }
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
      return (await sent, .failed(.badEntry))
    }
    try await host.send(.accept)
    let received = await FileReceiving.receive(offered, on: host, into: target.store(at: "/in"), progress: taken)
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

  @Test("a transfer whose sender goes before done keeps what was written, standing at the file and its bytes")
  func cut() async throws {
    let target = FileTree()
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 9, name: "a"))
    let place = try #require(WirePath(["a"]))
    let entry = try #require(FileEntry(path: place, changed: 0, item: .file(size: 9, runs: false)))
    try await viewer.send(.entry(entry))
    try await viewer.send(.data(try #require(FileData(Data("1234".utf8)))))
    try await viewer.finish()
    let arrival = await FileReceiving.receive(offer, on: host, into: target.store(at: "/in"))
    guard case .cut(let partial) = arrival else {
      Issue.record("not cut: \(arrival)")
      return
    }
    #expect(partial.held == (0, 4) && partial.written == 4)
    #expect(target.node("/in/a") == .file(Data("1234".utf8), runs: false))
    #expect(!target.events.contains("discard /in"))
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
    let cancelled = Mutex(false)
    let pace = FileSending.Pace(
      piece: { 4 },
      sent: { _ in 3_000_000 },
      wait: { _ in
        stall.yield()
        for await _ in cancels {
          break
        }
        cancelled.withLock { $0 = true }
        throw CancellationError()
      },
      cancelled: { cancelled.withLock { $0 } }
    )
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _ in }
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

  @Test("a refusal of what is no longer offered, in answer to an offer, fails the transfer as a bad entry")
  func goneAnswersOnlyAFetch() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(Data("x".utf8), runs: false)])
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: Self.pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _ in }
    )
    _ = try await host.next()
    try await host.send(.refuse(.gone))
    #expect(await sent == .failed(.badEntry))
    #expect(try await host.next() == .failed(.badEntry))
    await viewer.end()
    await host.end()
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
      progress: { _ in }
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
      progress: { _ in }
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
      progress: { _ in }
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

  // The pace, also counting the bytes it is told left: those on the wire.
  private static func counting(_ pace: FileSending.Pace, into wire: Recorder<Int>) -> FileSending.Pace {
    var counting = pace
    counting.sent = { bytes in
      wire.record(bytes)
      return pace.sent(bytes)
    }
    return counting
  }

  // Sends one file of these bytes and says how each side ended, what arrived, and the bytes of files handed and on
  // the wire.
  private static func roundTrip(
    _ bytes: Data,
    pace: FileSending.Pace = Self.wide
  ) async throws -> (sent: FileEnd, arrived: FileTree.Node?, handed: UInt64, wire: UInt64) {
    let source = FileTree(["/d": .folder, "/d/a": .file(bytes, runs: false)])
    let target = FileTree()
    let handed = Recorder<UInt64>()
    let wire = Recorder<Int>()
    let (sent, _) = try await Self.transfer(
      ["/d/a"],
      from: source,
      into: target,
      pace: Self.counting(pace, into: wire),
      progress: handed.record
    )
    return (sent, target.node("/in/a"), handed.last ?? 0, UInt64(wire.all.reduce(0, +)))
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

  @Test("an empty file, a one-byte file and a short log arrive whole")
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

  @Test("a folder of code takes under a third of its bytes on the wire, while progress counts its own")
  func codeFolder() async throws {
    var nodes: [String: FileTree.Node] = ["/d": .folder, "/d/src": .folder]
    for index in 0..<60 {
      nodes["/d/src/file\(index).swift"] = .file(.prose(3_000 + index * 300), runs: false)
    }
    let source = FileTree(nodes)
    let target = FileTree()
    let handed = Recorder<UInt64>()
    let wire = Recorder<Int>()
    let (sent, _) = try await Self.transfer(
      ["/d/src"],
      from: source,
      into: target,
      pace: Self.counting(Self.wide, into: wire),
      progress: handed.record
    )
    #expect(sent == .landed(FileLanding(outcome: .saved, name: "src")))
    let walk = FileWalk([URL(filePath: "/d/src")], source: source.source)
    #expect(handed.last == walk.bytes)
    #expect(UInt64(wire.all.reduce(0, +)) * 3 < walk.bytes)
    for (path, node) in nodes where path.hasPrefix("/d/src/") {
      #expect(target.node("/in" + path.dropFirst(2)) == node)
    }
  }

  @Test(
    "every piece size from 1 byte up carries packed blocks whole",
    arguments: [1, 2, 3, 7, 64, 1_000, 4_096, 65_536]
  )
  func pieceSizes(_ size: Int) async throws {
    let bytes = Data.logLines(size < 64 ? 40_000 : 300_000)
    let pace = FileSending.Pace(piece: { size }, sent: { _ in 0 }, wait: { _ in })
    let trip = try await Self.roundTrip(bytes, pace: pace)
    #expect(trip.sent == .landed(FileLanding(outcome: .saved, name: "a")))
    #expect(trip.arrived == .file(bytes, runs: false))
    #expect(trip.wire < trip.handed)
  }

  @Test("progress ends on exactly the files' bytes, through packed blocks and plain ones")
  func progressExact() async throws {
    // Blocks of noise go as they are, and the log after them, in the same file, packed.
    let mixed = Data.noise(1_200_000) + Data.logLines(1_500_000)
    let source = FileTree([
      "/d": .folder, "/d/f": .folder, "/d/f/mixed": .file(mixed, runs: false),
      "/d/f/notes": .file(.prose(200_000), runs: false),
    ])
    let target = FileTree()
    let seen = Mutex<[UInt64]>([])
    let (sent, _) = try await Self.transfer(
      ["/d/f"],
      from: source,
      into: target,
      pace: Self.wide,
      progress: { handed in seen.withLock { $0.append(handed) } }
    )
    #expect(sent == .landed(FileLanding(outcome: .saved, name: "f")))
    #expect(target.node("/in/f/mixed") == .file(mixed, runs: false))
    let handed = seen.withLock { $0 }
    let total = FileWalk([URL(filePath: "/d/f")], source: source.source).bytes
    #expect(handed.last == total)
    let steps = zip(handed, handed.dropFirst())
    #expect(steps.allSatisfy { $0 <= $1 })
  }

  @Test("a receiver's progress counts the files' bytes it wrote, through packed blocks and plain ones, to the offer's")
  func receiverProgress() async throws {
    let mixed = Data.noise(1_200_000) + Data.logLines(1_500_000)
    let source = FileTree([
      "/d": .folder, "/d/f": .folder, "/d/f/mixed": .file(mixed, runs: false),
      "/d/f/notes": .file(.prose(200_000), runs: false),
    ])
    let seen = Recorder<UInt64>()
    let (_, received) = try await Self.transfer(
      ["/d/f"],
      from: source,
      into: FileTree(),
      pace: Self.wide,
      taken: seen.record
    )
    #expect(received == .arrived(["f"]))
    let taken = seen.all
    #expect(taken.last == FileWalk([URL(filePath: "/d/f")], source: source.source).bytes)
    let steps = zip(taken, taken.dropFirst())
    #expect(steps.allSatisfy { $0 < $1 })
  }

  @Test("a block over three credit windows arrives, as credit comes back for each slice taken")
  func blockOverWindow() async throws {
    // One file, one block: noise with a log after it packs by about a tenth, to over three windows.
    let bytes =
      Data.noise(880_000)
      + Data.logLines(120_000)
      .prefix(120_000)
    let pace = FileSending.Pace(piece: { FileData.longest }, sent: { _ in 0 }, wait: { _ in }, rate: { 20_000_000 })
    let trip = try await Self.roundTrip(bytes, pace: pace)
    #expect(trip.sent == .landed(FileLanding(outcome: .saved, name: "a")))
    #expect(trip.arrived == .file(bytes, runs: false))
    #expect(trip.wire > UInt64(3 * FileCredit.window))
    #expect(trip.wire < trip.handed)
  }

  @Test("a cancel in the middle of a block tells the other Mac, and nothing is kept there")
  func cancelledInBlock() async throws {
    let source = FileTree(["/d": .folder, "/d/a": .file(.logLines(300_000), runs: false)])
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source.source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let (stalls, stall) = AsyncStream<Void>.makeStream()
    let (cancels, cancel) = AsyncStream<Void>.makeStream()
    let waits = Mutex(0)
    let cancelled = Mutex(false)
    // The block's header and two of its slices go; the sender then waits until the person cancels.
    let pace = FileSending.Pace(
      piece: { 1_000 },
      sent: { _ in 3_000_000 },
      wait: { _ in
        guard
          waits.withLock({
            $0 += 1
            return $0
          }) == 3
        else {
          return
        }
        stall.yield()
        for await _ in cancels {
          break
        }
        cancelled.withLock { $0 = true }
        throw CancellationError()
      },
      cancelled: { cancelled.withLock { $0 } }
    )
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source.source,
      pace: pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _ in }
    )
    _ = try await host.next()
    try await host.send(.accept)
    async let received = FileReceiving.receive(offer, on: host, into: target.store(at: "/in"))
    var waiting = stalls.makeAsyncIterator()
    _ = await waiting.next()
    cancel.yield()
    #expect(await received == .failed(.cancelled))
    #expect(target.events == ["discard /in"])
    await host.end()
    #expect(await sent == .failed(.cancelled))
    await viewer.end()
  }

  @Test("a sender waiting for a block acts on a cancel when the block comes")
  func cancelledMaking() async throws {
    let tree = FileTree(["/d": .folder, "/d/a": .file(.logLines(300_000), runs: false)])
    // The maker is held inside its first read until the person has cancelled.
    let (reading, read) = AsyncStream<Void>.makeStream()
    let held = DispatchSemaphore(value: 0)
    let source = FileSource(
      look: tree.source.look,
      list: tree.source.list,
      open: { url in
        tree.source.open(url)
          .map { file in
            FileRead(
              read: { count in
                read.yield()
                held.wait()
                return file.read(count)
              },
              close: file.close
            )
          }
      }
    )
    let target = FileTree()
    let walk = FileWalk([URL(filePath: "/d/a")], source: source)
    let offer = try Self.offer(walk)
    let (viewer, host, _) = SideStream<FileMessage>.memoryPair()
    let cancelled = Mutex(false)
    // Nothing of the block goes once it comes: not even its header.
    let onWire = Mutex(0)
    let pace = FileSending.Pace(
      piece: { FileData.longest },
      sent: { bytes in
        onWire.withLock { $0 += bytes }
        return 0
      },
      wait: { _ in },
      cancelled: { cancelled.withLock { $0 } }
    )
    async let sent = FileSending.send(
      walk,
      as: offer,
      on: viewer,
      source: source,
      pace: pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _ in }
    )
    _ = try await host.next()
    try await host.send(.accept)
    async let received = FileReceiving.receive(offer, on: host, into: target.store(at: "/in"))
    var reads = reading.makeAsyncIterator()
    _ = await reads.next()
    cancelled.withLock { $0 = true }
    // Every read after the first goes on at once.
    for _ in 0..<100 {
      held.signal()
    }
    #expect(await received == .failed(.cancelled))
    #expect(target.events == ["discard /in"])
    await host.end()
    #expect(await sent == .failed(.cancelled))
    #expect(onWire.withLock { $0 } == 0)
    await viewer.end()
  }

  @Test("progress through a packed block counts its files' bytes as its slices go, not all at its header")
  func progressInBlock() async throws {
    let bytes = Data.logLines(300_000)
    let seen = Mutex<[UInt64]>([])
    let pace = FileSending.Pace(piece: { 1_000 }, sent: { _ in 0 }, wait: { _ in })
    let source = FileTree(["/d": .folder, "/d/a": .file(bytes, runs: false)])
    let (sent, _) = try await Self.transfer(
      ["/d/a"],
      from: source,
      into: FileTree(),
      pace: pace,
      progress: { handed in seen.withLock { $0.append(handed) } }
    )
    #expect(sent == .landed(FileLanding(outcome: .saved, name: "a")))
    let handed = seen.withLock { $0 }
    let total = UInt64(bytes.count)
    let between = handed.filter { $0 > 0 && $0 < total }
    #expect(between.count > 10)
    #expect(handed.last == total)
  }
}
