import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Security
import Synchronization
import Testing

@testable import EchoHost
@testable import EchoViewer

/// A viewer and a shared Mac against each other in one process, through the in-memory link.
struct ViewerAndSharedMacTests {
  private let seal = TestSeal.make()
  @Test(
    "every frame the shared Mac sends is acknowledged as it arrives, even one that can't be decoded, and a copy made there reaches the viewer when it lets go"
  )
  func acknowledged() async throws {
    let (viewer, host, close) = Link.memoryPair(
      viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
      host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
    )
    let acknowledged = Mutex(0)
    let (frames, output) = AsyncStream<EncodedFrame>.makeStream()
    let (notices, notify) = AsyncStream<Notice>.makeStream()
    let capturing = Capturing(
      displays: { Displays(firstOf: []) },
      start: { StreamStarted(generation: 1, display: $0.display, width: $0.width, height: $0.height) },
      acknowledged: { _, _ in acknowledged.withLock { $0 += 1 } },
      probed: { _, _, _ in },
      dropped: { _ in },
      blocked: { _ in },
      keyFrame: { _ in },
      finish: {
        output.finish()
        notify.finish()
      },
      frames: frames,
      notices: notices,
      displayChanges: AsyncStream { $0.finish() }
    )
    let copied = Recorder<ClipboardText>()
    let text = try #require(ClipboardText("copied on work"))
    let copies = Mutex<[ClipboardCopy]>([.text(text)])
    let session = ViewerSession(
      identity: try #require(Self.identity()),
      name: "Home",
      store: PairedMacsStore(
        file: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString),
        seal: seal
      ),
      clock: ManualClock(),
      copied: { copied.record($0) },
      report: { _ in },
      dial: { _, _, _, _ async throws(LinkError) in throw .closed }
    )
    let (locks, report) = AsyncStream<Bool>.makeStream()
    let posting = Posting(
      post: { _ in },
      show: { _ in },
      mayControl: { true },
      point: { _, _ in nil },
      drop: { _, _ in false },
      copied: { copies.withLock { $0.popLast() } },
      copy: { _ in false },
      locks: locks,
      finish: { report.finish() }
    )
    async let shared: Void? = try? HostSession.run(
      host,
      capturing: capturing,
      posting: posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    async let watching: Void? = try? session.run(viewer, name: "work")
    for count in 1...3 {
      output.yield(
        EncodedFrame(
          id: UInt32(count),
          generation: 1,
          qp: 30,
          isKey: true,
          isSharpening: false,
          parameterSets: [],
          units: Data([0, 0, 0, 1, 2]),
          capturedAt: 1,
          encodedAt: 2
        )
      )
      await eventually { acknowledged.withLock { $0 } >= count }
    }
    session.send(.letGo(LetGo()))
    await eventually { copied.last == text }
    close()
    _ = await shared
    _ = await watching
    #expect(acknowledged.withLock { $0 } == 3)
  }

  @Test(
    "a new Mac pairs through the code both people check, is remembered, gets in, and its window's size starts the picture"
  )
  func pairsIntoSession() async throws {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let hostIdentity = try #require(
      SecKeyCreateRandomKey(attributes as CFDictionary, nil)
        .flatMap { Identity(privateKey: $0, name: "work", counter: .unsaved()) }
    )
    let viewerIdentity = try #require(Self.identity())
    let (viewer, host, close) = Link.memoryPair(viewer: viewerIdentity.keyHash, host: hostIdentity.keyHash)
    let started = Mutex<[Viewport]>([])
    let (frames, output) = AsyncStream<EncodedFrame>.makeStream()
    let (notices, notify) = AsyncStream<Notice>.makeStream()
    let capturing = Capturing(
      displays: { Displays(firstOf: []) },
      start: { viewport in
        started.withLock { $0.append(viewport) }
        return StreamStarted(generation: 1, display: viewport.display, width: viewport.width, height: viewport.height)
      },
      acknowledged: { _, _ in },
      probed: { _, _, _ in },
      dropped: { _ in },
      blocked: { _ in },
      keyFrame: { _ in },
      finish: {
        output.finish()
        notify.finish()
      },
      frames: frames,
      notices: notices,
      displayChanges: AsyncStream { $0.finish() }
    )
    let (locks, report) = AsyncStream<Bool>.makeStream()
    let posting = Posting(
      post: { _ in },
      show: { _ in },
      mayControl: { true },
      point: { _, _ in nil },
      drop: { _, _ in false },
      copied: { nil },
      copy: { _ in false },
      locks: locks,
      finish: { report.finish() }
    )
    let hostStore = PairedMacsStore(file: Self.file(), seal: seal)
    let states = Recorder<HostState>()
    let service = HostService(
      identity: hostIdentity,
      name: "work",
      store: hostStore,
      clock: ManualClock(),
      capturing: { _ in capturing },
      posting: { posting },
      report: { states.record($0) }
    )
    async let served: Void = service.serve(host)
    let session = ViewerSession(
      identity: viewerIdentity,
      name: "Home",
      store: PairedMacsStore(file: Self.file(), seal: seal),
      clock: ManualClock(),
      copied: { _ in },
      report: { _ in },
      dial: { _, _, _, _ async throws(LinkError) in viewer }
    )
    async let visit: Void? = try? session.connect(to: "work", called: "work", expecting: nil) { _ in true }
    await eventually { states.last?.request != nil }
    let code = try #require(states.last?.request?.code.digits)
    await service.decide(true, code: code, control: true, remember: true)
    await eventually { states.last?.viewer == "Home" }
    let viewport = Viewport(display: 1, width: 1600, height: 1000)
    session.resize(viewport)
    await eventually { started.withLock { $0 } == [viewport] }
    #expect(await hostStore.mac(with: viewerIdentity.keyHash)?.mayConnectHere == true)
    close()
    await served
    _ = await visit
    #expect(started.withLock { $0 } == [viewport])
  }

  private static func file() -> URL {
    FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
  }

  private static func identity() -> Identity? {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    return SecKeyCreateRandomKey(attributes as CFDictionary, nil)
      .flatMap { Identity(privateKey: $0, name: "Home", counter: .unsaved()) }
  }
}
