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
      progress: { _, _ in }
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
}
