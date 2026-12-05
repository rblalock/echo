import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoHost

// Files and pictures copied on the shared Mac, offered as the viewer lets go and fetched by it, against a session.
struct OffersTests {
  // How a fetch was answered: refused, or offered and received whole into the viewer's tree, by the names at its top.
  private enum Fetched: Equatable {
    case refused(FileRefusal)
    case received(FileOffer, [String])
    case ended
  }

  private let keys = (
    viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
    host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
  )
  private static let files = FileTree([
    "/d": .folder, "/d/report.pdf": .file(Data("%PDF".utf8), runs: false), "/d/notes": .folder,
    "/d/notes/a.txt": .file(Data("hello".utf8), runs: false),
  ])
  private static let report = ClipboardCopy.files([URL(filePath: "/d/report.pdf")])

  // A session on the shared Mac whose clipboard finds these copies in turn, run while `body` plays the viewer.
  private func session<Value>(
    copies: [ClipboardCopy?],
    hands: FakeHands = FakeHands(),
    screen: FakeScreen = FakeScreen(),
    pause: @escaping @Sendable (Duration) async throws -> Void = ManualClock.never,
    landing: Landing = .refusing,
    sent: @escaping @Sendable (String, Int) async -> Void = { _, _ in },
    files: FileTree = Self.files,
    _ body: (Link) async throws -> Value
  ) async throws -> Value {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    hands.copies.withLock { $0 = copies }
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: hands.posting,
      mayControl: true,
      pause: pause,
      ended: AsyncStream { _ in },
      told: { _ in },
      landing: landing,
      sent: sent,
      files: files.source,
      paceWait: { _ in },
      dragWait: { _ in }
    )
    // Answered once the session runs, so what the viewer opens comes to the session, not before it.
    _ = try await Self.answered(on: viewer)
    let value = try await body(viewer)
    close()
    _ = await session
    return value
  }

  // Whether a clock probe sent now is answered; the control lane is read in order, so what came before it was read.
  @discardableResult
  private static func answered(on viewer: Link) async throws -> Bool {
    let id = UInt32.random(in: 1...UInt32.max)
    try await viewer.control.send(.clockProbe(ClockProbe(id: id, sent: 42)))
    while true {
      if case .clockReply(let reply) = try await viewer.control.receive(), reply.id == id {
        return true
      }
    }
  }

  // Lets go, and reads the control lane until the shared Mac says something of what was copied.
  private static func letGo(_ viewer: Link) async throws -> ControlMessage {
    try await viewer.input.send(.letGo(LetGo()))
    while true {
      let message = try await viewer.control.receive()
      switch message {
      case .filesOffered, .notice(.filesUnreadable):
        return message
      default:
        continue
      }
    }
  }

  // Lets go, expecting an offer.
  private static func offered(_ viewer: Link) async throws -> FilesOffered {
    guard case .filesOffered(let offered) = try await letGo(viewer) else {
      Issue.record("nothing was offered")
      throw CancellationError()
    }
    return offered
  }

  // Fetches an offer on a new stream, taking what comes into `target`, as a viewer does.
  private static func fetch(_ id: UInt32, on viewer: Link, into target: FileTree = FileTree()) async throws -> Fetched {
    let stream = try await viewer.openFileStream()
    try await stream.send(.fetch(try #require(FileFetch(id: id))))
    let fetched: Fetched
    switch try await stream.next() {
    case .offer(let offer):
      try await stream.send(.accept)
      let arrival = await FileReceiving.receive(offer, on: stream, into: target.store(at: "/in"))
      if case .arrived(let roots) = arrival {
        try await stream.send(.landed(FileLanding(outcome: .onClipboard, name: roots.first ?? "")))
        fetched = .received(offer, roots)
      } else {
        fetched = .ended
      }
    case .refuse(let refusal):
      fetched = .refused(refusal)
    default:
      fetched = .ended
    }
    try? await stream.finish()
    await stream.end()
    return fetched
  }

  // Whether nothing more comes on a stream: it ended, or was cut, as a read cut short cuts it.
  private static func ended(_ stream: SideStream<FileMessage>) async -> Bool {
    let next = try? await stream.next()
    return next == nil
  }

  @Test("files copied here are offered on a let go and fetched whole, told to the picture, and a picture as one item")
  func offeredAndFetched() async throws {
    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2])
    let copies = [ClipboardCopy.files([URL(filePath: "/d/report.pdf"), URL(filePath: "/d/notes")]), .picture(png)]
    let target = FileTree()
    let screen = FakeScreen()
    try await session(copies: copies, screen: screen) { viewer in
      let files = try await Self.offered(viewer)
      #expect(files.purpose == .pastedFiles)
      #expect(files.items == 3)
      #expect(files.bytes == 9)
      #expect(files.name == "report.pdf")
      let fetched = try await Self.fetch(files.id, on: viewer, into: target)
      let offer = try #require(FileOffer(purpose: .pastedFiles, items: 3, bytes: 9, name: "report.pdf"))
      #expect(fetched == .received(offer, ["report.pdf", "notes"]))
      #expect(target.node("/in/notes/a.txt") == .file(Data("hello".utf8), runs: false))
      #expect(screen.sideSent.withLock { $0 } > Int(files.bytes))
      let picture = try await Self.offered(viewer)
      #expect(picture.purpose == .pastedPicture)
      #expect(picture.items == 1)
      #expect(picture.bytes == UInt64(png.count))
      #expect(picture.id > files.id)
    }
  }

  @Test("a copy that can't be read isn't offered, and the viewer is told once a session")
  func unreadable() async throws {
    let missing = ClipboardCopy.files([URL(filePath: "/d/gone")])
    let hands = FakeHands()
    try await session(copies: [missing, missing, Self.report], hands: hands) { viewer in
      #expect(try await Self.letGo(viewer) == .notice(.filesUnreadable))
      try await viewer.input.send(.letGo(LetGo()))
      await eventually { hands.copies.withLock { $0.count } == 1 }
      // The second said nothing, so the next thing said is the offer of the third.
      guard case .filesOffered = try await Self.letGo(viewer) else {
        Issue.record("the viewer was told again")
        return
      }
    }
  }

  @Test("a newer copy takes the offer's place, and an old number, or one already fetched, is refused as gone")
  func replacedAndOnce() async throws {
    try await session(copies: [Self.report, Self.report]) { viewer in
      let first = try await Self.offered(viewer)
      let second = try await Self.offered(viewer)
      #expect(try await Self.fetch(first.id, on: viewer) == .refused(.gone))
      #expect(try await Self.fetch(UInt32.max, on: viewer) == .refused(.gone))
      guard case .received = try await Self.fetch(second.id, on: viewer) else {
        Issue.record("the standing offer wasn't sent")
        return
      }
      #expect(try await Self.fetch(second.id, on: viewer) == .refused(.gone))
    }
  }

  @Test("a fetch is judged again as it comes: one while the screen is locked is refused so")
  func lockedAtFetch() async throws {
    let hands = FakeHands()
    try await session(copies: [Self.report], hands: hands) { viewer in
      let offered = try await Self.offered(viewer)
      hands.lock(true)
      // The lock reaches the session before the fetch: the viewer is told of it first.
      while try await viewer.control.receive() != .notice(.locked) {}
      #expect(try await Self.fetch(offered.id, on: viewer) == .refused(.locked))
      // Handed back to the clipboard, to be offered again once the screen is unlocked.
      #expect(hands.handedBack.withLock { $0 } == 1)
    }
  }

  @Test("a copy found while the screen is locked waits on the clipboard, and is offered once it is unlocked")
  func waitsForUnlock() async throws {
    let hands = FakeHands()
    try await session(copies: [Self.report], hands: hands) { viewer in
      hands.lock(true)
      while try await viewer.control.receive() != .notice(.locked) {}
      try await viewer.input.send(.letGo(LetGo()))
      await eventually { hands.looks.withLock { $0 } == 1 }
      #expect(hands.copies.withLock { $0.count } == 1)
      hands.lock(false)
      while try await viewer.control.receive() != .notice(.unlocked) {}
      _ = try await Self.offered(viewer)
    }
  }

  @Test("a fetch under way stops once the screen locks, the viewer told it was cancelled, and the copy goes again")
  func lockedDuringFetch() async throws {
    let big = FileTree(["/d": .folder, "/d/big": .file(.noise(4 * FileCredit.window), runs: false)])
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    hands.copies.withLock { $0 = [.files([URL(filePath: "/d/big")])] }
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      files: big.source,
      paceWait: { _ in }
    )
    try await Self.answered(on: viewer)
    let offered = try await Self.offered(viewer)
    let stream = try await viewer.openFileStream()
    try await stream.send(.fetch(try #require(FileFetch(id: offered.id))))
    guard case .offer(let offer) = try await stream.next() else {
      Issue.record("no offer came")
      return
    }
    try await stream.send(.accept)
    // Held at the credit window while nothing is read; locked meanwhile.
    hands.lock(true)
    while try await viewer.control.receive() != .notice(.locked) {}
    let target = FileTree()
    let arrival = await FileReceiving.receive(offer, on: stream, into: target.store(at: "/in"))
    #expect(arrival == .failed(.cancelled))
    // Ending this side lets the sender's transfer end.
    await stream.end()
    await eventually { hands.handedBack.withLock { $0 } == 1 }
    close()
    _ = await session
  }

  @Test("what the viewer fetched is reported for the banner, and a picture isn't")
  func reportedSent() async throws {
    let sent = Recorder<String>()
    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    let report: @Sendable (String, Int) async -> Void = { name, count in sent.record("\(name) \(count)") }
    try await session(copies: [Self.report, .picture(png)], sent: report) { viewer in
      _ = try await Self.fetch(try await Self.offered(viewer).id, on: viewer)
      let picture = try await Self.offered(viewer).id
      _ = try await Self.fetch(picture, on: viewer)
      // Served after the picture's fetch has wholly ended, report and all.
      #expect(try await Self.fetch(picture, on: viewer) == .refused(.gone))
    }
    #expect(sent.all == ["report.pdf 1"])
  }

  @Test("a stream that starts with neither an offer nor a fetch is ended, and one that says nothing holds no other")
  func door() async throws {
    let clock = ManualClock()
    let pause: @Sendable (Duration) async throws -> Void = { try await clock.sleep(for: $0) }
    try await session(copies: [Self.report], pause: pause) { viewer in
      let offered = try await Self.offered(viewer)
      let stray = try await viewer.openFileStream()
      try await stray.send(.accept)
      #expect(await Self.ended(stray))
      await stray.end()
      let silent = try await viewer.openFileStream()
      guard case .received = try await Self.fetch(offered.id, on: viewer) else {
        Issue.record("a silent stream held the fetch after it")
        return
      }
      // The probes, the Accessibility check and the silent stream's first word wait on the clock.
      await eventually { clock.sleeping == 3 }
      clock.advance(by: FileDoor.firstWord)
      #expect(await Self.ended(silent))
      await silent.end()
    }
  }

  // Presses the primary button and waits for the press to be noted, as the drag pasteboard's count is read.
  private static func press(_ viewer: Link, hands: FakeHands) async throws {
    let noted = hands.dragCounts.withLock { $0 }
    try await viewer.input.send(.click(try #require(Click(button: Click.primary, down: true, count: 1, x: 1, y: 1))))
    await eventually { hands.dragCounts.withLock { $0 } > noted }
  }

  // Whether the shared Mac offers a drag before it notes the next press: the drag pasteboard is read in turn, so an
  // offer would have gone before it, and before the answer to a probe sent after it.
  private static func offersNothing(_ viewer: Link, hands: FakeHands) async throws -> Bool {
    try await press(viewer, hands: hands)
    let probe = UInt32.random(in: 1...UInt32.max)
    try await viewer.control.send(.clockProbe(ClockProbe(id: probe, sent: 42)))
    while true {
      switch try await viewer.control.receive() {
      case .dragOffered:
        return false
      case .clockReply(let reply) where reply.id == probe:
        return true
      default:
        continue
      }
    }
  }

  @Test("a drag begun under the press is offered as it leaves the picture, by the names it goes by, then fetched")
  func draggedOut() async throws {
    let hands = FakeHands()
    let dragged = [URL(filePath: "/d/report.pdf"), URL(filePath: "/d/notes")]
    let target = FileTree()
    try await session(copies: [], hands: hands) { viewer in
      try await Self.press(viewer, hands: hands)
      hands.drag.withLock { $0 = DragLook.Named(count: $0.count + 1, files: dragged, promises: 0) }
      try await viewer.input.send(.draggedOut(DraggedOut()))
      var offered: DragOffered?
      while offered == nil {
        if case .dragOffered(let message) = try await viewer.control.receive() {
          offered = message
        }
      }
      let drag = try #require(offered)
      #expect(drag.items.map(\.name) == ["report.pdf", "notes"])
      #expect(drag.items.map(\.kind) == [.file, .folder])
      let fetched = try await Self.fetch(drag.id, on: viewer, into: target)
      let offer = try #require(FileOffer(purpose: .dragged, items: 3, bytes: 9, name: "report.pdf"))
      #expect(fetched == .received(offer, ["report.pdf", "notes"]))
      #expect(try await Self.fetch(drag.id, on: viewer) == .refused(.gone))
    }
  }

  // Begins a drag of `files` under a press, carries it out, and reads the control lane until it is offered.
  private static func dragged(_ files: [URL], from viewer: Link, hands: FakeHands) async throws -> DragOffered {
    try await press(viewer, hands: hands)
    hands.drag.withLock { $0 = DragLook.Named(count: $0.count + 1, files: files, promises: 0) }
    try await viewer.input.send(.draggedOut(DraggedOut()))
    while true {
      if case .dragOffered(let message) = try await viewer.control.receive() {
        return message
      }
    }
  }

  @Test("a drag takes the place of a copy standing, and a drag fetched while the screen is locked is refused so")
  func dragReplacesCopy() async throws {
    let hands = FakeHands()
    try await session(copies: [Self.report], hands: hands) { viewer in
      let copy = try await Self.offered(viewer)
      let drag = try await Self.dragged([URL(filePath: "/d/notes")], from: viewer, hands: hands)
      #expect(drag.id > copy.id)
      #expect(try await Self.fetch(copy.id, on: viewer) == .refused(.gone))
      hands.lock(true)
      while try await viewer.control.receive() != .notice(.locked) {}
      #expect(try await Self.fetch(drag.id, on: viewer) == .refused(.locked))
      // A drag is the person's act under their press, never offered again by itself.
      #expect(hands.handedBack.withLock { $0 } == 0)
    }
  }

  @Test(
    "a dragged item gone by the time it is fetched fails as unreadable, and one of nothing there isn't offered"
  )
  func draggedItemGone() async throws {
    let hands = FakeHands()
    let files = FileTree([
      "/d": .folder, "/d/report.pdf": .file(Data("%PDF".utf8), runs: false), "/d/notes": .folder,
      "/d/notes/a.txt": .file(Data("hello".utf8), runs: false),
    ])
    try await session(copies: [], hands: hands, files: files) { viewer in
      let drag = try await Self.dragged([URL(filePath: "/d/report.pdf")], from: viewer, hands: hands)
      #expect(files.move("/d/report.pdf", to: "/d/moved.pdf"))
      let stream = try await viewer.openFileStream()
      try await stream.send(.fetch(try #require(FileFetch(id: drag.id))))
      #expect(try await stream.next() == .failed(.couldntRead))
      await stream.end()
      try await Self.press(viewer, hands: hands)
      hands.drag.withLock { $0 = DragLook.Named(count: $0.count + 1, files: [URL(filePath: "/d/gone")], promises: 0) }
      try await viewer.input.send(.draggedOut(DraggedOut()))
      #expect(try await Self.offersNothing(viewer, hands: hands))
    }
  }

  @Test("a drag the viewer carries out with no press, or one begun before the press, is never offered")
  func dragNotUnderThePress() async throws {
    let hands = FakeHands()
    let dragged = [URL(filePath: "/d/report.pdf")]
    try await session(copies: [], hands: hands) { viewer in
      hands.drag.withLock { $0 = DragLook.Named(count: 5, files: dragged, promises: 0) }
      try await viewer.input.send(.draggedOut(DraggedOut()))
      #expect(try await Self.offersNothing(viewer, hands: hands))
      try await viewer.input.send(.draggedOut(DraggedOut()))
      #expect(try await Self.offersNothing(viewer, hands: hands))
    }
  }

  @Test("an offer of what is dragged out of the picture, sent by the viewer, is a bad entry at the door")
  func draggedFromTheViewer() async throws {
    try await session(copies: []) { viewer in
      let stream = try await viewer.openFileStream()
      try await stream.send(.offer(try #require(FileOffer(purpose: .dragged, items: 1, bytes: 1, name: "a"))))
      #expect(try await stream.next() == .failed(.badEntry))
      await stream.end()
    }
  }

  @Test("a fetch leaving goes while a drop arriving waits, and the drop then lands")
  func bothWays() async throws {
    let landing = FakeLanding()
    try await session(copies: [Self.report], landing: landing.landing) { viewer in
      let offered = try await Self.offered(viewer)
      // A drop accepted and then held, its file half sent.
      let drop = try await viewer.openFileStream()
      try await drop.send(.offer(try #require(FileOffer(purpose: .dropped, items: 1, bytes: 8, name: "a"))))
      #expect(try await drop.next() == .accept)
      let path = try #require(WirePath(["a"]))
      let entry = try #require(FileEntry(path: path, changed: 0, item: .file(size: 8, runs: false)))
      try await drop.send(.entry(entry))
      guard case .received = try await Self.fetch(offered.id, on: viewer) else {
        Issue.record("the fetch waited for the drop")
        return
      }
      try await drop.send(.data(try #require(FileData(Data("12345678".utf8)))))
      try await drop.send(.done)
      #expect(try await drop.next() == .landed(FileLanding(outcome: .shown, name: "a")))
      await drop.end()
    }
  }

  @Test("a viewer that fetches and never reads leaves the session answering")
  func neverReads() async throws {
    let big = FileTree(["/d": .folder, "/d/big": .file(.noise(4 * FileCredit.window), runs: false)])
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    hands.copies.withLock { $0 = [.files([URL(filePath: "/d/big")])] }
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      files: big.source,
      paceWait: { _ in }
    )
    try await Self.answered(on: viewer)
    let offered = try await Self.offered(viewer)
    let stream = try await viewer.openFileStream()
    try await stream.send(.fetch(try #require(FileFetch(id: offered.id))))
    guard case .offer = try await stream.next() else {
      Issue.record("no offer came")
      return
    }
    try await stream.send(.accept)
    #expect(try await Self.answered(on: viewer))
    close()
    _ = await session
    await stream.end()
  }

  @Test("a fetch the link cut goes on from where it stopped on the viewer's next session, and lands once, whole")
  func cutThenResumed() async throws {
    let big = Data.noise(1_000_000)
    let files = FileTree(["/c": .folder, "/c/big": .file(big, runs: false)])
    let fetches = HeldTransfers<Offered>(pause: ManualClock.never)
    let target = FileTree()
    let hands = FakeHands()
    hands.copies.withLock { $0 = [.files([URL(filePath: "/c/big")])] }
    // The first session: the viewer takes part of the copy, then the link is cut under both.
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    async let first: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      fetches: fetches,
      files: files.source,
      paceWait: { _ in }
    )
    _ = try await Self.answered(on: viewer)
    let offered = try await Self.offered(viewer)
    let stream = try await viewer.openFileStream()
    try await stream.send(.fetch(try #require(FileFetch(id: offered.id))))
    guard case .offer(let offer) = try await stream.next() else {
      Issue.record("nothing was offered on the stream")
      return
    }
    try await stream.send(.accept)
    var breaking = target.store(at: "/in")
    let file = breaking.file
    let written = Mutex(0)
    breaking.file = { path in
      file(path)
        .map { opened in
          FileWrite(
            write: { bytes in
              if written.withLock({ count in
                count += bytes.count
                return count > 300_000
              }) {
                close()
              }
              return opened.write(bytes)
            },
            close: opened.close
          )
        }
    }
    guard case .cut(let partial) = await FileReceiving.receive(offer, on: stream, into: breaking) else {
      Issue.record("the fetch wasn't cut")
      return
    }
    await stream.end()
    close()
    _ = await first
    // The next session: the viewer takes it up where it stands.
    let (next, nextHost, closeNext) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    async let second: Void? = try? HostSession.run(
      nextHost,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      fetches: fetches,
      files: files.source,
      paceWait: { _ in }
    )
    _ = try await Self.answered(on: next)
    let resuming = try await next.openFileStream()
    try await resuming.send(.resume(FileResume(offer: offer)))
    let arrival = await FileReceiving.resume(partial, on: resuming)
    #expect(arrival == .arrived(["big"]))
    #expect(target.node("/in/big") == .file(big, runs: false))
    #expect(target.events.contains("reopen /in/big at \(partial.held.offset)") && partial.held.offset > 0)
    try await resuming.send(.landed(FileLanding(outcome: .onClipboard, name: "big")))
    try? await resuming.finish()
    await resuming.end()
    closeNext()
    _ = await second
  }
}
