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
      sideSent: { _, _ in },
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
      copied: { _ in copies.withLock { $0.popLast() } },
      again: {},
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
      sideSent: { _, _ in },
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
      copied: { _ in nil },
      again: {},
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

  @Test("a dropped folder of text arrives whole while frames go on arriving")
  func droppedFolder() async throws {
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
      sideSent: { _, _ in },
      keyFrame: { _ in },
      finish: {
        output.finish()
        notify.finish()
      },
      frames: frames,
      notices: notices,
      displayChanges: AsyncStream { $0.finish() }
    )
    var nodes: [String: FileTree.Node] = ["/d": .folder, "/d/src": .folder, "/d/src/inner": .folder]
    for index in 0..<30 {
      nodes["/d/src/file\(index).swift"] = .file(.prose(4_000 + index * 100), runs: false)
      nodes["/d/src/inner/log\(index).txt"] = .file(.logLines(2_000), runs: false)
    }
    let source = FileTree(nodes)
    let target = FileTree()
    let folder = ArrivalFolder(
      room: { 1 << 40 },
      arrival: { (target.store(at: "/in"), URL(filePath: "/in")) },
      keep: { $0 },
      reveal: { _ in },
      clear: {}
    )
    let landing = Landing(folder: folder, spot: { _ in DropSpot() }, save: { _, _ in nil })
    let (arrivals, arrived) = AsyncStream<String>.makeStream()
    let transfers = Transfers(source: source.source, pause: { _ in }, report: { _ in })
    let session = ViewerSession(
      identity: try #require(Self.identity()),
      name: "Home",
      store: PairedMacsStore(file: Self.file(), seal: seal),
      clock: ManualClock(),
      copied: { _ in },
      transfers: transfers,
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
      copied: { _ in nil },
      again: {},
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
      told: { _ in },
      landing: landing,
      arrived: { name, _ in arrived.yield(name) }
    )
    async let watching: Void? = try? session.run(viewer, name: "work")
    var sent = 0
    func frame() {
      sent += 1
      output.yield(
        EncodedFrame(
          id: UInt32(sent),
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
    }
    frame()
    await eventually { acknowledged.withLock { $0 } >= 1 }
    transfers.add(FileDrop(files: [URL(filePath: "/d/src")], x: 1, y: 2))
    for _ in 0..<3 {
      frame()
    }
    var landed = arrivals.makeAsyncIterator()
    #expect(await landed.next() == "src")
    frame()
    await eventually { acknowledged.withLock { $0 } >= sent }
    for (path, node) in nodes where path.hasPrefix("/d/src/") {
      #expect(target.node("/in" + path.dropFirst(2)) == node)
    }
    close()
    _ = await shared
    _ = await watching
  }

  @Test("files copied on the shared Mac are on the viewer's clipboard after it lets go, while frames go on arriving")
  func copiedThere() async throws {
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
      sideSent: { _, _ in },
      keyFrame: { _ in },
      finish: {
        output.finish()
        notify.finish()
      },
      frames: frames,
      notices: notices,
      displayChanges: AsyncStream { $0.finish() }
    )
    let copiedThere = FileTree([
      "/d": .folder, "/d/report.pdf": .file(Data("%PDF".utf8), runs: false), "/d/notes": .folder,
      "/d/notes/a.txt": .file(.prose(40_000), runs: false),
    ])
    let copies = Mutex<[ClipboardCopy]>([.files([URL(filePath: "/d/report.pdf"), URL(filePath: "/d/notes")])])
    let target = FileTree()
    let pasted = Recorder<ClipboardFiles>()
    let folder = ArrivalFolder(
      room: { 1 << 40 },
      arrival: { (target.store(at: "/in"), URL(filePath: "/in")) },
      keep: { $0 },
      reveal: { _ in },
      clear: {}
    )
    let bringing = Bringing(folder: folder) { files, _ in
      pasted.record(files)
      return true
    }
    let fetches = Fetches(bringing: bringing, pause: ManualClock.never, elapsed: { .zero }, report: { _ in })
    let session = ViewerSession(
      identity: try #require(Self.identity()),
      name: "Home",
      store: PairedMacsStore(file: Self.file(), seal: seal),
      clock: ManualClock(),
      copied: { _ in },
      offered: { fetches.offer($0, from: $1, writes: true) },
      fetches: fetches,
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
      copied: { files in files ? copies.withLock { $0.popLast() } : nil },
      again: {},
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
      told: { _ in },
      files: copiedThere.source,
      paceWait: { _ in }
    )
    async let watching: Void? = try? session.run(viewer, name: "work")
    var sent = 0
    func frame() {
      sent += 1
      output.yield(
        EncodedFrame(
          id: UInt32(sent),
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
    }
    frame()
    await eventually { acknowledged.withLock { $0 } >= 1 }
    fetches.letGo(since: 0)
    session.send(.letGo(LetGo()))
    for _ in 0..<3 {
      frame()
    }
    await eventually { pasted.last != nil }
    #expect(pasted.last == .files([URL(filePath: "/in/report.pdf"), URL(filePath: "/in/notes")]))
    #expect(target.node("/in/notes/a.txt") == copiedThere.node("/d/notes/a.txt"))
    await eventually { acknowledged.withLock { $0 } >= sent }
    close()
    _ = await shared
    _ = await watching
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
