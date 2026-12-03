import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Security
import Synchronization
import Testing

@testable import EchoViewer

struct ViewerSessionTests {
  private let seal = TestSeal.make()
  private let viewerKey = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let hostKey = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))

  @Test("a connected viewer reports the display it is told about, notices, and the round trip while stats show")
  func connected() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let reports = Mutex<[ViewerState]>([])
    let session = try makeSession { state in reports.withLock { $0.append(state) } }
    session.showStats(true)
    async let run: Void? = try? session.run(viewer, name: "work")
    let display = DisplayInfo(id: 1, name: "", pixelWidth: 3456, pixelHeight: 2234, pointWidth: 1728, pointHeight: 1117)
    try await host.control.send(.displays(Displays(firstOf: [display])))
    guard case .clockProbe(let probe) = try await host.control.receive() else {
      Issue.record("no clock probe")
      return
    }
    try await host.control.send(.clockReply(ClockReply(id: probe.id, sent: probe.sent, received: 5, replied: 5)))
    try await host.control.send(.notice(.locked))
    await eventually {
      guard case .connected(let watching) = reports.withLock({ $0.last }) else {
        return false
      }
      return watching.locked
    }
    close()
    _ = await run
    guard case .connected(let watching) = reports.withLock({ $0.last }) else {
      Issue.record("not connected")
      return
    }
    #expect(watching.display == display)
    #expect(watching.roundTrip != nil)
    #expect(watching.locked)
  }

  @Test("five seconds without a clock reply end the session, so the visit connects again rather than waiting on QUIC")
  func deadLink() async throws {
    let (viewer, _, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let clock = ManualClock()
    let session = try makeSession(clock: clock) { _ in }
    async let run: Void? = try? session.run(viewer, name: "work")
    // Just past five seconds, a quarter second at a time; the session then ends by itself.
    for _ in 0..<21 {
      await eventually { clock.sleeping == 3 }
      clock.advance(by: .milliseconds(250))
    }
    _ = await run
    close()
  }

  @Test("the shared Mac's clock probes are answered at once, with its own send time back")
  func answersProbes() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let session = try makeSession { _ in }
    async let run: Void? = try? session.run(viewer, name: "work")
    try await host.control.send(.clockProbe(ClockProbe(id: 7, sent: 42)))
    var reply: ClockReply?
    while reply == nil {
      if case .clockReply(let answer) = try await host.control.receive() {
        reply = answer
      }
    }
    #expect(reply?.id == 7)
    #expect(reply?.sent == 42)
    close()
    _ = await run
  }

  @Test("input sent from the viewer leaves stamped with when it was sent, so the shared Mac can judge it")
  func stamped() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let session = try makeSession { _ in }
    async let run: Void? = try? session.run(viewer, name: "work")
    let before = HostTime.now()
    session.send(.key(try #require(Key(code: 1, down: true, modifiers: []))))
    var sent: UInt64?
    while sent == nil {
      let message = try await host.input.receive()
      sent = message.sent
    }
    #expect(try #require(sent) >= before)
    #expect(try #require(sent) <= HostTime.now())
    close()
    _ = await run
  }

  @Test("a second without a clock reply pauses the picture as silent, and the next reply brings it back")
  func silence() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let reports = Mutex<[ViewerState]>([])
    let clock = ManualClock()
    let session = try makeSession(clock: clock) { state in reports.withLock { $0.append(state) } }
    async let run: Void? = try? session.run(viewer, name: "work")
    let silent = { () -> Bool? in
      guard case .connected(let watching) = reports.withLock({ $0.last }) else {
        return nil
      }
      return watching.silent
    }
    await eventually { silent() == false }
    // All three of the session's loops asleep before each step (probes, stats, silence), so none misses one.
    for _ in 0..<6 {
      await eventually { clock.sleeping == 3 }
      clock.advance(by: .milliseconds(250))
    }
    await eventually { silent() == true }
    try await host.control.send(.clockReply(ClockReply(id: 1, sent: 1, received: 2, replied: 2)))
    await eventually { silent() == false }
    #expect(silent() == false)
    close()
    _ = await run
  }

  @Test("told the session ended, the viewer shows it and leaves at once, without the shared Mac closing the link")
  func endedLeaves() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let reports = Mutex<[ViewerState]>([])
    let session = try makeSession { state in reports.withLock { $0.append(state) } }
    try await host.control.send(.notice(.ended))
    await #expect(throws: LinkError.closed) {
      try await session.run(viewer, name: "work")
    }
    guard case .connected(let watching) = reports.withLock({ $0.last }) else {
      Issue.record("the ending wasn't shown")
      close()
      return
    }
    #expect(watching.ended)
    close()
  }

  @Test("a Mac that doesn't let this one in is not remembered")
  func notRemembered() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let store = PairedMacsStore(file: Self.file(), seal: seal)
    let session = try makeSession(store: store, dial: { _, _, _, _ in viewer }, report: { _ in })
    async let refuse: Void = {
      _ = try? await host.control.receive()
      close()
    }()
    await #expect(throws: LinkError.refused("work")) {
      try await session.connect(to: "work", called: "work", expecting: nil) { _ in true }
    }
    await refuse
    #expect(await store.macs.isEmpty)
  }

  @Test("a session the other Mac ended keeps its link, with its pings stopped, rather than letting it go")
  func keepsALinkEndedThere() async throws {
    let quieted = Mutex(0)
    let (viewer, host, close) = Link.memoryPair(
      viewer: viewerKey,
      host: hostKey,
      quiet: { quieted.withLock { $0 += 1 } }
    )
    let session = try makeSession(dial: { _, _, _, _ in viewer }, report: { _ in })
    async let leave: Void = {
      _ = try? await host.control.receive()
      close()
    }()
    _ = try? await session.connect(to: "work", called: "work", expecting: nil) { _ in true }
    await leave
    #expect(quieted.withLock { $0 } == 1)
  }

  @Test("a Mac paired under one address is known under another, by the key its handshake proved")
  func knownByKey() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let store = PairedMacsStore(file: Self.file(), seal: seal)
    try await store.remember(PairedMac(name: "work", address: "work", key: hostKey, mayConnectHere: false))
    let reports = Mutex<[ViewerState]>([])
    let session = try makeSession(
      store: store,
      dial: { _, _, _, _ in viewer },
      report: { state in reports.withLock { $0.append(state) } }
    )
    async let connect: Void? = try? session.connect(to: "100.64.187.73", called: "100.64.187.73", expecting: nil) {
      _ in true
    }
    guard case .hello = try await host.control.receive() else {
      Issue.record("no hello")
      return
    }
    try await host.control.send(.welcome(Welcome(name: "work", paired: true)))
    _ = try await host.control.receive()
    close()
    _ = await connect
    let connected = reports.withLock { states in
      states.contains { if case .connected = $0 { true } else { false } }
    }
    #expect(connected)
  }

  @Test("a Mac paired at this address is dialled for its key even when none is given, as on a reconnect after pairing")
  func pinnedAfterPairing() async throws {
    let store = PairedMacsStore(file: Self.file(), seal: seal)
    try await store.remember(PairedMac(name: "work", address: "work", key: hostKey, mayConnectHere: false))
    let asked = Mutex<KeyHash?>(nil)
    let session = try makeSession(
      store: store,
      dial: { _, _, _, key throws(LinkError) in
        asked.withLock { $0 = key }
        throw .closed
      },
      report: { _ in }
    )
    _ = try? await session.connect(to: "work", called: "work", expecting: nil) { _ in true }
    #expect(asked.withLock { $0 } == hostKey)
  }

  private func makeSession(
    clock: ManualClock = ManualClock(),
    store: PairedMacsStore? = nil,
    dial: @escaping ViewerSession.Dial = { _, _, _, _ in throw .closed },
    report: @escaping @Sendable (ViewerState) -> Void
  ) throws -> ViewerSession {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let identity = try #require(
      SecKeyCreateRandomKey(attributes as CFDictionary, nil)
        .flatMap { Identity(privateKey: $0, name: "Home", counter: .unsaved()) }
    )
    return ViewerSession(
      identity: identity,
      name: "Home",
      store: store ?? PairedMacsStore(file: Self.file(), seal: seal),
      clock: clock,
      copied: { _ in },
      report: report,
      dial: dial
    )
  }

  private static func file() -> URL {
    FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
  }
}
