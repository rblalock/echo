import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoHost

struct ArrivalsTests {
  private let keys = (
    viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
    host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
  )
  private static let pace = FileSending.Pace(piece: { FileData.longest }, sent: { _ in 0 }, wait: { _ in })
  // The receiver here always ends its direction, so the wait for it never has to run out.
  private static let never: @Sendable () async -> Void = { try? await ManualClock.never(.seconds(1)) }

  // A session on the shared Mac's end, and what the viewer's drop, or paste, of `files` from `source` ended as.
  private func drop(
    _ files: [String],
    from source: FileSource,
    as purpose: FilePurpose = .dropped,
    hands: FakeHands = FakeHands(),
    landing: FakeLanding,
    mayControl: Bool = true,
    arrived: @escaping @Sendable (String, Int) async -> Void = { _, _ in },
    before: @Sendable (Link) async throws -> Void = { _ in },
    during: (@Sendable (Link) async throws -> Void)? = nil
  ) async throws -> FileEnd {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: hands.posting,
      mayControl: mayControl,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      landing: landing.landing,
      arrived: arrived
    )
    // A stream opened before the session takes them is ended at once: opened once a probe is answered.
    try await viewer.control.send(.clockProbe(ClockProbe(id: 1, sent: 42)))
    while true {
      if case .clockReply = try await viewer.control.receive() {
        break
      }
    }
    try await before(viewer)
    let walk = FileWalk(files.map { URL(filePath: $0) }, source: source)
    let dropped = purpose == .dropped
    let offer = try #require(
      FileOffer(
        purpose: purpose,
        x: dropped ? 10 : 0,
        y: dropped ? 20 : 0,
        items: UInt32(walk.items.count),
        bytes: walk.bytes,
        name: walk.roots.first ?? ""
      )
    )
    let stream = try await viewer.openFileStream()
    let end = await FileSending.send(
      walk,
      as: offer,
      on: stream,
      source: source,
      pace: during.map { Self.pace(once: $0, viewer) } ?? Self.pace,
      cancelling: { _ in },
      lingering: Self.never,
      progress: { _ in }
    )
    await stream.end()
    close()
    _ = await session
    return end
  }

  // A pace that, at the first wait after something was sent, runs `during` once, while the transfer is under way.
  private static func pace(
    once during: @escaping @Sendable (Link) async throws -> Void,
    _ viewer: Link
  ) -> FileSending.Pace {
    let ran = Mutex(false)
    return FileSending.Pace(
      piece: { FileData.longest },
      sent: { _ in .max },
      wait: { _ in
        let first = ran.withLock { ran in
          defer { ran = true }
          return !ran
        }
        if first {
          try await during(viewer)
        }
      }
    )
  }

  private static func tree() -> FileTree {
    FileTree(["/d": .folder, "/d/report.pdf": .file(Data("%PDF".utf8), runs: false)])
  }

  @Test("a dropped file arrives whole, is dropped where it was let go, and the viewer hears so")
  func droppedThere() async throws {
    let hands = FakeHands()
    hands.takesDrops.withLock { $0 = true }
    let landing = FakeLanding()
    let end = try await drop(["/d/report.pdf"], from: Self.tree().source, hands: hands, landing: landing)
    #expect(end == .landed(FileLanding(outcome: .dropped, name: "report.pdf")))
    #expect(landing.tree.node("/arriving/report.pdf") == .file(Data("%PDF".utf8), runs: false))
  }

  @Test("what a drop hands over is kept out of the session's folder first, so the app that took it can still read it")
  func handedOverKept() async throws {
    let hands = FakeHands()
    hands.takesDrops.withLock { $0 = true }
    let landing = FakeLanding()
    _ = try await drop(["/d/report.pdf"], from: Self.tree().source, hands: hands, landing: landing)
    #expect(landing.kept.withLock { $0 } == [[URL(filePath: "/arriving/report.pdf")]])
    #expect(hands.drops.withLock { $0 } == [[URL(filePath: "/kept/report.pdf")]])
  }

  @Test("a drop not taken is saved into the folder under the point, a Finder window's or the desktop's")
  func savedInFolder() async throws {
    let landing = FakeLanding()
    let folder = URL(filePath: "/Users/x/Desktop")
    landing.under.withLock { $0 = DropSpot(window: 3, folder: folder) }
    let end = try await drop(["/d/report.pdf"], from: Self.tree().source, landing: landing)
    #expect(end == .landed(FileLanding(outcome: .saved, name: "report.pdf")))
    #expect(landing.saved.withLock { $0.map(\.folder) } == [folder])
  }

  @Test("a drop not taken anywhere else is shown in Finder where it is kept, and never put in Downloads")
  func shown() async throws {
    let landing = FakeLanding()
    let end = try await drop(["/d/report.pdf"], from: Self.tree().source, landing: landing)
    #expect(end == .landed(FileLanding(outcome: .shown, name: "report.pdf")))
    #expect(landing.saved.withLock { $0.isEmpty })
    #expect(landing.revealed.withLock { $0 } == [[URL(filePath: "/kept/report.pdf")]])
  }

  @Test("a Mac that may only watch is refused, and told so, and nothing arrives")
  func watchOnly() async throws {
    let landing = FakeLanding()
    let end = try await drop(["/d/report.pdf"], from: Self.tree().source, landing: landing, mayControl: false)
    #expect(end == .refused(.notAllowed))
    #expect(landing.tree.paths.isEmpty)
    #expect(landing.kept.withLock { $0.isEmpty })
  }

  @Test("an offer is refused while the screen is locked")
  func locked() async throws {
    let hands = FakeHands()
    let landing = FakeLanding()
    let end = try await drop(
      ["/d/report.pdf"],
      from: Self.tree().source,
      hands: hands,
      landing: landing,
      before: { viewer in
        hands.lock(true)
        // Answered once the session has heard the lock: a notice follows it.
        while try await viewer.control.receive() != .notice(.locked) {}
      }
    )
    #expect(end == .refused(.locked))
  }

  @Test("what arrived is reported for the banner, and what a session left goes as it ends")
  func reported() async throws {
    let landing = FakeLanding()
    let heard = Recorder<String>()
    let tree = FileTree([
      "/d": .folder, "/d/a.txt": .file(Data("a".utf8), runs: false), "/d/b.txt": .file(Data("b".utf8), runs: false),
    ])
    _ = try await drop(
      ["/d/a.txt", "/d/b.txt"],
      from: tree.source,
      landing: landing,
      arrived: { name, count in heard.record("\(name) \(count)") }
    )
    #expect(heard.all == ["a.txt 2"])
    #expect(landing.cleared.withLock { $0 } == 1)
  }

  @Test("pasted files go to Echo's own folder and onto the clipboard, never to Downloads")
  func pastedFiles() async throws {
    let hands = FakeHands()
    let landing = FakeLanding()
    let heard = Recorder<String>()
    let end = try await drop(
      ["/d/report.pdf"],
      from: Self.tree().source,
      as: .pastedFiles,
      hands: hands,
      landing: landing,
      arrived: { name, count in heard.record("\(name) \(count)") }
    )
    #expect(end == .landed(FileLanding(outcome: .onClipboard, name: "report.pdf")))
    #expect(landing.kept.withLock { $0 } == [[URL(filePath: "/arriving/report.pdf")]])
    #expect(hands.pasted.withLock { $0 } == [.files([URL(filePath: "/kept/report.pdf")])])
    #expect(hands.drops.withLock { $0.isEmpty })
    #expect(landing.saved.withLock { $0.isEmpty } && landing.revealed.withLock { $0.isEmpty })
    #expect(heard.all == ["report.pdf 1"])
  }

  @Test("a pasted picture goes onto the clipboard from memory: nothing is written, and the banner stays as it was")
  func pastedPicture() async throws {
    let hands = FakeHands()
    let landing = FakeLanding()
    let heard = Recorder<String>()
    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data("picture".utf8)
    let end = try await drop(
      ["/Picture.png"],
      from: .bytes(png, at: URL(filePath: "/Picture.png")),
      as: .pastedPicture,
      hands: hands,
      landing: landing,
      arrived: { name, count in heard.record("\(name) \(count)") }
    )
    #expect(end == .landed(FileLanding(outcome: .onClipboard, name: "Picture.png")))
    #expect(hands.pasted.withLock { $0 } == [.picture(png)])
    #expect(landing.tree.paths.isEmpty)
    #expect(landing.kept.withLock { $0.isEmpty })
    #expect(heard.all.isEmpty)
  }

  @Test("a paste the clipboard won't take fails, and the viewer hears so")
  func pasteNotTaken() async throws {
    let hands = FakeHands()
    hands.takesPastes.withLock { $0 = false }
    let end = try await drop(
      ["/d/report.pdf"],
      from: Self.tree().source,
      as: .pastedFiles,
      hands: hands,
      landing: FakeLanding()
    )
    #expect(end == .failed(.couldntWrite))
  }

  @Test("a pasted picture that isn't a PNG fails, and nothing goes on the clipboard")
  func pastedNotPicture() async throws {
    let hands = FakeHands()
    let end = try await drop(
      ["/Picture.png"],
      from: .bytes(Data("not a picture".utf8), at: URL(filePath: "/Picture.png")),
      as: .pastedPicture,
      hands: hands,
      landing: FakeLanding()
    )
    #expect(end == .failed(.badEntry))
    #expect(hands.pasted.withLock { $0.isEmpty })
  }

  @Test("a paste that arrives once this Mac locked leaves nothing there, and doesn't touch the clipboard")
  func pasteControlLost() async throws {
    let hands = FakeHands()
    let landing = FakeLanding()
    let end = try await drop(
      ["/d/report.pdf"],
      from: Self.tree().source,
      as: .pastedFiles,
      hands: hands,
      landing: landing,
      during: { viewer in
        hands.lock(true)
        // The session has heard the lock once its notice comes.
        while try await viewer.control.receive() != .notice(.locked) {}
      }
    )
    #expect(end == .failed(.cancelled))
    #expect(hands.pasted.withLock { $0.isEmpty })
    #expect(landing.tree.paths.isEmpty)
    #expect(landing.kept.withLock { $0.isEmpty })
  }

  // One session on the shared Mac's end with `drops` held across sessions, run while `body` plays the viewer, handed
  // its end of the link and a call that cuts the link under both. Returns once the session has ended.
  private func session<Value: Sendable>(
    drops: HeldTransfers<HeldDrop>,
    landing: FakeLanding,
    _ body: @Sendable (Link, @escaping @Sendable () -> Void) async throws -> Value
  ) async throws -> Value {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    hands.takesDrops.withLock { $0 = true }
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      landing: landing.landing,
      drops: drops
    )
    try await viewer.control.send(.clockProbe(ClockProbe(id: 1, sent: 42)))
    while true {
      if case .clockReply = try await viewer.control.receive() {
        break
      }
    }
    let value = try await body(viewer, close)
    close()
    _ = await session
    return value
  }

  private static let big = Data.noise(1_000_000)

  private static let bigTree = FileTree(["/d": .folder, "/d/big": .file(big, runs: false)])

  private static func bigDrop() throws -> (walk: FileWalk, offer: FileOffer) {
    let walk = FileWalk([URL(filePath: "/d/big")], source: bigTree.source)
    let offer = try #require(FileOffer(purpose: .dropped, x: 10, y: 20, items: 1, bytes: walk.bytes, name: "big"))
    return (walk, offer)
  }

  // Sends the big drop on a new stream, cutting the link once more than a credit window has gone, so the shared Mac
  // has written some of it.
  private static func cutDrop(_ viewer: Link, _ close: @escaping @Sendable () -> Void) async throws -> FileEnd {
    let (walk, offer) = try bigDrop()
    let pieces = Mutex(0)
    let pace = FileSending.Pace(
      piece: { FileData.longest },
      sent: { _ in 3_000_000 },
      wait: { _ in
        if pieces.withLock({ count in
          count += 1
          return count == 10
        }) {
          close()
        }
      }
    )
    let stream = try await viewer.openFileStream()
    let end = await FileSending.send(
      walk,
      as: offer,
      on: stream,
      source: bigTree.source,
      pace: pace,
      cancelling: { _ in },
      lingering: never,
      progress: { _ in }
    )
    await stream.end()
    return end
  }

  // Takes up the big drop on a new stream, as the viewer does on its next session.
  private static func resumeDrop(_ viewer: Link) async throws -> FileEnd {
    let (walk, offer) = try bigDrop()
    let resume = FileResume(offer: offer)
    let stream = try await viewer.openFileStream()
    try await stream.send(.resume(resume))
    let end = await FileSending.resume(
      walk,
      as: resume,
      on: stream,
      source: bigTree.source,
      pace: pace,
      cancelling: { _ in },
      lingering: never,
      progress: { _ in }
    )
    await stream.end()
    return end
  }

  @Test("a drop the link cut lands once, whole, after the viewer takes it up on its next session")
  func cutThenResumed() async throws {
    let drops = HeldTransfers<HeldDrop>(pause: ManualClock.never, discard: { $0.discard() })
    let landing = FakeLanding()
    #expect(try await session(drops: drops, landing: landing) { try await Self.cutDrop($0, $1) } == .cut)
    #expect(landing.tree.node("/held/big") != nil)
    let resumed = try await session(drops: drops, landing: landing) { viewer, _ in try await Self.resumeDrop(viewer) }
    #expect(resumed == .landed(FileLanding(outcome: .dropped, name: "big")))
    #expect(landing.tree.node("/arriving/big") == .file(Self.big, runs: false))
    let reopened = landing.tree.events.first { $0.hasPrefix("reopen /arriving/big at ") }
    #expect(reopened != nil && reopened != "reopen /arriving/big at 0")
  }

  @Test("a resume of a drop that had landed answers its landing, and nothing comes twice")
  func landedAnswered() async throws {
    let drops = HeldTransfers<HeldDrop>(pause: ManualClock.never, discard: { $0.discard() })
    let landing = FakeLanding()
    let first = try await session(drops: drops, landing: landing) { viewer, _ in
      let (walk, offer) = try Self.bigDrop()
      let stream = try await viewer.openFileStream()
      let end = await FileSending.send(
        walk,
        as: offer,
        on: stream,
        source: Self.bigTree.source,
        pace: Self.pace,
        cancelling: { _ in },
        lingering: Self.never,
        progress: { _ in }
      )
      await stream.end()
      return end
    }
    let again = try await session(drops: drops, landing: landing) { viewer, _ in try await Self.resumeDrop(viewer) }
    #expect(again == first)
    let made = landing.tree.events.filter { $0 == "file /arriving/big" }
    #expect(made.count == 1)
  }

  @Test("a resume of a drop that isn't held is refused as gone")
  func nothingHeld() async throws {
    let drops = HeldTransfers<HeldDrop>(pause: ManualClock.never, discard: { $0.discard() })
    let end = try await session(drops: drops, landing: FakeLanding()) { viewer, _ in try await Self.resumeDrop(viewer) }
    #expect(end == .refused(.gone))
  }

  @Test("a drop taken up that no longer fits is refused, and what was held of it is thrown away")
  func resumeRoom() async throws {
    let drops = HeldTransfers<HeldDrop>(pause: ManualClock.never, discard: { $0.discard() })
    let landing = FakeLanding()
    _ = try await session(drops: drops, landing: landing) { try await Self.cutDrop($0, $1) }
    landing.room.withLock { $0 = Int64(Room.spare) + 1 }
    let end = try await session(drops: drops, landing: landing) { viewer, _ in try await Self.resumeDrop(viewer) }
    #expect(end == .refused(.noRoom))
    #expect(landing.tree.events.last == "discard /held")
  }

  @Test("a drop whose held folder can't be taken back is refused as gone, as a resume can't say otherwise")
  func folderNotTaken() async throws {
    let drops = HeldTransfers<HeldDrop>(pause: ManualClock.never, discard: { $0.discard() })
    let landing = FakeLanding()
    _ = try await session(drops: drops, landing: landing) { try await Self.cutDrop($0, $1) }
    landing.tree.put(.folder, at: "/arriving")
    let end = try await session(drops: drops, landing: landing) { viewer, _ in try await Self.resumeDrop(viewer) }
    #expect(end == .refused(.gone))
  }

  @Test("a paste the link cut isn't held: taking it up finds nothing")
  func pasteNotHeld() async throws {
    let drops = HeldTransfers<HeldDrop>(pause: ManualClock.never, discard: { $0.discard() })
    let landing = FakeLanding()
    let paste = try #require(FileOffer(purpose: .pastedFiles, items: 1, bytes: UInt64(Self.big.count), name: "big"))
    _ = try await session(drops: drops, landing: landing) { viewer, close in
      let walk = FileWalk([URL(filePath: "/d/big")], source: Self.bigTree.source)
      let stream = try await viewer.openFileStream()
      let pieces = Mutex(0)
      let pace = FileSending.Pace(
        piece: { FileData.longest },
        sent: { _ in 3_000_000 },
        wait: { _ in
          if pieces.withLock({ count in
            count += 1
            return count == 10
          }) {
            close()
          }
        }
      )
      let end = await FileSending.send(
        walk,
        as: paste,
        on: stream,
        source: Self.bigTree.source,
        pace: pace,
        cancelling: { _ in },
        lingering: Self.never,
        progress: { _ in }
      )
      await stream.end()
      return end
    }
    let held = await drops.take(keys.viewer, offer: paste)
    #expect(held == nil)
  }
}
