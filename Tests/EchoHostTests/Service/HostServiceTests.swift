import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Security
import Testing

@testable import EchoHost

struct HostServiceTests {
  private let viewerKey = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let hostKey = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))

  @Test("an unknown Mac asking brings up the code; allowed and remembered, it is saved with the choice to control")
  func allowedAndRemembered() async throws {
    let (service, store, _, states) = try make()
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    async let entered = Admission.enter(
      viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) { _ in true }
    let code = try await waitForRequest(states)
    await service.decide(true, code: code, control: false, remember: true)
    #expect(try await entered == "work")
    let saved = await store.mac(with: viewerKey)
    #expect(saved?.mayConnectHere == true)
    #expect(saved?.mayControl == false)
    await eventually { states.last?.viewer != nil }
    #expect(states.last?.viewerMayControl == false)
    close()
    await served
  }

  @Test("a Mac allowed without being remembered gets in this once and is asked again next time")
  func allowedOnce() async throws {
    let (service, store, _, states) = try make()
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    async let entered = Admission.enter(
      viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) { _ in true }
    let code = try await waitForRequest(states)
    await service.decide(true, code: code, control: true, remember: false)
    #expect(try await entered == "work")
    #expect(await store.mac(with: viewerKey) == nil)
    close()
    await served
  }

  @Test("a Mac stopped, then allowed again at the prompt, gets in: the person here chose that")
  func allowAfterStop() async throws {
    let (service, _, _, states) = try make()
    let first = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedFirst: Void = service.serve(first.host)
    async let enteredFirst = Admission.enter(
      first.viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) {
      _ in true
    }
    await service.decide(true, code: try await waitForRequest(states), control: true, remember: false)
    _ = try await enteredFirst
    await eventually { states.last?.viewer != nil }
    await service.stopSession()
    first.close()
    await servedFirst
    let again = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedAgain: Void = service.serve(again.host)
    async let enteredAgain = Admission.enter(
      again.viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) {
      _ in true
    }
    await service.decide(true, code: try await waitForRequest(states), control: true, remember: false)
    _ = try await enteredAgain
    await eventually { states.last?.viewer == "Home" }
    #expect(states.last?.viewer == "Home")
    again.close()
    await servedAgain
  }

  @Test("a decision about another code than the waiting request's is ignored")
  func boundToCode() async throws {
    let (service, store, _, states) = try make()
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    async let entered = try? Admission.enter(
      viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) { _ in true }
    let code = try await waitForRequest(states)
    await service.decide(true, code: code == "000000" ? "111111" : "000000", control: true, remember: true)
    #expect(states.last?.request?.code.digits == code)
    #expect(await store.mac(with: viewerKey) == nil)
    await service.decide(false, code: code, control: false, remember: false)
    _ = await entered
    close()
    await served
  }

  @Test("while one Mac waits for the person, another can't take its place")
  func oneRequest() async throws {
    let (service, _, _, states) = try make()
    let first = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let second = Link.memoryPair(viewer: KeyHash(bytes: Data(repeating: 7, count: 32)), host: hostKey)
    async let servedFirst: Void = service.serve(first.host)
    async let enteredFirst = try? Admission.enter(
      first.viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) {
      _ in true
    }
    let code = try await waitForRequest(states)
    async let servedSecond: Void = service.serve(second.host)
    await #expect(throws: LinkError.declined("work")) {
      try await Admission.enter(
        second.viewer,
        calling: "work",
        as: "stranger",
        knowsMac: false,
        pause: ManualClock.never
      ) { _ in true }
    }
    #expect(states.last?.request?.code.digits == code)
    await service.decide(false, code: code, control: false, remember: false)
    _ = await enteredFirst
    first.close()
    second.close()
    await servedFirst
    await servedSecond
  }

  @Test("a Mac may ask three times a minute at most, so a code can't be tried until it matches, and again a minute on")
  func triesLimited() async throws {
    let (service, _, clock, states) = try make()
    for attempt in 0..<4 {
      let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
      async let served: Void = service.serve(host)
      if attempt < 3 {
        async let entered = try? Admission.enter(
          viewer,
          calling: "work",
          as: "Home",
          knowsMac: false,
          pause: ManualClock.never
        ) { _ in true
        }
        let code = try await waitForRequest(states)
        await service.decide(false, code: code, control: false, remember: false)
        _ = await entered
      } else {
        await #expect(throws: LinkError.declined("work")) {
          try await Admission.enter(
            viewer,
            calling: "work",
            as: "Home",
            knowsMac: false,
            pause: ManualClock.never
          ) { _ in true }
        }
      }
      close()
      await served
    }
    // A minute on, a Mac may ask again.
    clock.advance(by: .seconds(60))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    async let entered = try? Admission.enter(
      viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) { _ in true }
    let code = try await waitForRequest(states)
    await service.decide(false, code: code, control: false, remember: false)
    _ = await entered
    close()
    await served
  }

  @Test("a request nobody answers is withdrawn after a minute")
  func expires() async throws {
    let (service, _, clock, states) = try make()
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    async let entered = try? Admission.enter(
      viewer,
      calling: "work",
      as: "Home",
      knowsMac: false,
      pause: ManualClock.never
    ) { _ in true }
    _ = try await waitForRequest(states)
    await eventually { clock.sleeping >= 1 }
    clock.advance(by: Admission.decisionWindow)
    await eventually { states.last?.request == nil }
    #expect(await entered == nil)
    close()
    await served
  }

  @Test("Stop ends the session for good: the viewer is told it ended, so it never connects again by itself")
  func stopTells() async throws {
    let (service, store, _, states) = try make()
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    await service.endSession()
    var told = false
    while !told {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    close()
    await served
    #expect(told)
  }

  @Test("an update waits for the connected Mac to finish, and for its viewer to stop coming back, to close sharing")
  func updateWaitsForSession() async throws {
    let (service, store, clock, states) = try make()
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) { _ in
      true
    }
    await eventually { states.last?.viewer != nil }
    #expect(await service.closeIfIdle() == .retry(after: IdleRule.busyRetry))
    close()
    await served
    clock.advance(by: ComeBack.within - .seconds(1))
    #expect(await service.closeIfIdle() == .retry(after: .seconds(1)))
    clock.advance(by: .seconds(1))
    #expect(await service.closeIfIdle() == .closed)
    let lettings = states.all.filter { $0.viewer != nil }.count
    let again = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedAgain: Void = service.serve(again.host)
    _ = try? await Admission.enter(again.viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never)
    {
      _ in true
    }
    again.close()
    await servedAgain
    #expect(states.all.filter { $0.viewer != nil }.count == lettings)
  }

  @Test("turning sharing off ends the session for good: the viewer is told, and stop returns once it is over")
  func sharingOff() async throws {
    let (service, store, _, states) = try make()
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    async let stopped: Void = service.stop()
    var told = false
    while !told {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    close()
    await stopped
    await served
    #expect(states.last?.viewer == nil)
  }

  @Test("another viewer's session ends the older one, which is told it ended rather than left to reconnect")
  func newerSession() async throws {
    let (service, store, _, states) = try make()
    let otherKey = KeyHash(bytes: Data(SHA256.hash(data: Data("other".utf8))))
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    try await store.remember(PairedMac(name: "Studio", address: nil, key: otherKey, mayConnectHere: true))
    let older = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedOlder: Void = service.serve(older.host)
    _ = try await Admission.enter(older.viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    let newer = Link.memoryPair(viewer: otherKey, host: hostKey)
    async let servedNewer: Void = service.serve(newer.host)
    _ = try await Admission.enter(newer.viewer, calling: "work", as: "Studio", knowsMac: true, pause: ManualClock.never)
    {
      _ in true
    }
    var told = false
    while !told {
      guard case .notice(let notice) = try await older.viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    older.close()
    await servedOlder
    newer.close()
    await servedNewer
    #expect(told)
  }

  @Test("the same viewer back on a new link takes its running picture, kept as its old session ended")
  func sameViewerAgain() async throws {
    let screen = FakeScreen(keeps: true)
    let (service, store, _, states) = try make(screen: screen)
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let older = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedOlder: Void = service.serve(older.host)
    _ = try await Admission.enter(older.viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    let newer = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedNewer: Void = service.serve(newer.host)
    _ = try await Admission.enter(newer.viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await servedOlder
    await eventually { screen.handedOver.withLock { $0 } == 1 }
    #expect(screen.kept.withLock { $0 } == 1)
    #expect(!screen.finished.withLock { $0 })
    older.close()
    newer.close()
    await servedNewer
  }

  @Test("a picture kept for a viewer that doesn't come back stops once its time runs out")
  func keptRunsOut() async throws {
    let screen = FakeScreen(keeps: true)
    let (service, store, clock, states) = try make(screen: screen)
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    close()
    await served
    #expect(screen.kept.withLock { $0 } == 1)
    #expect(!screen.finished.withLock { $0 })
    await eventually { clock.sleeping >= 1 }
    clock.advance(by: WarmCapture.keptFor)
    await eventually { screen.finished.withLock { $0 } }
    #expect(screen.handedOver.withLock { $0 } == 0)
  }

  @Test("Stop clicked while the same viewer's new session waits for the old one to let go ends the new one too")
  func stopDuringHandover() async throws {
    let (_, told, screen, states) = try await stoppedDuringHandover()
    #expect(told)
    #expect(screen.starts.withLock { $0 } == 0)
    #expect(states.last?.viewer == nil)
  }

  @Test(
    "after Stop during a handover nothing is left running, so turning sharing off still returns",
    .timeLimit(.minutes(1))
  )
  func stopAfterHandoverStop() async throws {
    let (service, _, _, _) = try await stoppedDuringHandover()
    await service.stop()
  }

  // The same viewer's new session waits for the old one to let go, and Stop is clicked meanwhile; both sessions are
  // over when it returns. Gives the service, whether the viewer was told the session ended, the screen and the states.
  private func stoppedDuringHandover() async throws -> (HostService, Bool, FakeScreen, Recorder<HostState>) {
    let hands = FakeHands(holdsFinish: true)
    let screen = FakeScreen()
    let (service, store, _, states) = try make(hands: hands, screen: screen)
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let older = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedOlder: Void = service.serve(older.host)
    _ = try await Admission.enter(older.viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    let newer = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedNewer: Void = service.serve(newer.host)
    _ = try await Admission.enter(newer.viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    // The old session began letting go as the new one ended it, so the new one is the session running, and waits.
    await eventually { hands.finishing.withLock { $0 } == 1 }
    await service.stopSession()
    hands.letFinish()
    var told = false
    while !told {
      guard case .notice(let notice) = try await newer.viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    newer.close()
    await servedNewer
    older.close()
    await servedOlder
    return (service, told, screen, states)
  }

  @Test("turning sharing off stops a picture kept for a viewer that may yet come back")
  func sharingOffStopsKept() async throws {
    let screen = FakeScreen(keeps: true)
    let (service, store, _, states) = try make(screen: screen)
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    close()
    await served
    #expect(screen.kept.withLock { $0 } == 1)
    await service.stop()
    await eventually { screen.finished.withLock { $0 } }
    #expect(screen.handedOver.withLock { $0 } == 0)
  }

  @Test("forgetting the connected Mac ends its session")
  func forgetEnds() async throws {
    let (service, store, _, states) = try make()
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    try await service.stopAllowing(viewerKey)
    close()
    await served
    #expect(states.last?.viewer == nil)
  }

  @Test("a Mac stopped whose notice was lost is told it ended when it comes back, and let in again two minutes on")
  func stopHolds() async throws {
    let (service, store, clock, states) = try make()
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let first = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedFirst: Void = service.serve(first.host)
    _ = try await Admission.enter(
      first.viewer,
      calling: "work",
      as: "Home",
      knowsMac: true,
      pause: ManualClock.never
    ) { _ in true }
    await eventually { states.last?.viewer != nil }
    await service.stopSession()
    // The link drops before the notice gets through.
    first.close()
    await servedFirst
    let again = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedAgain: Void = service.serve(again.host)
    _ = try await Admission.enter(
      again.viewer,
      calling: "work",
      as: "Home",
      knowsMac: true,
      pause: ManualClock.never
    ) { _ in true }
    var told = false
    while !told {
      guard case .notice(let notice) = try await again.viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    again.close()
    await servedAgain
    #expect(told)
    clock.advance(by: .seconds(121))
    let later = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let servedLater: Void = service.serve(later.host)
    _ = try await Admission.enter(
      later.viewer,
      calling: "work",
      as: "Home",
      knowsMac: true,
      pause: ManualClock.never
    ) { _ in true }
    await eventually { states.last?.viewer == "Home" }
    #expect(states.last?.viewer == "Home")
    later.close()
    await servedLater
  }

  @Test("after Stop nothing more is posted here, and the person here sees the session end at once")
  func stopIsAtOnce() async throws {
    let hands = FakeHands()
    let (service, store, _, states) = try make(hands: hands)
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.viewer != nil }
    await service.endSession()
    #expect(states.last?.viewer == nil)
    var told = false
    while !told {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    let before = hands.posted.withLock { $0.count }
    let key = InputMessage.key(try #require(Key(code: 1, down: true, modifiers: [])))
    try? await viewer.input.send(key.stamped(HostTime.now()))
    close()
    await served
    #expect(hands.posted.withLock { $0.count } == before)
  }

  @Test("a Mac let in while sharing is being turned off is told it ended, and never starts a session")
  func arrivesWhileClosing() async throws {
    let (service, store, _, states) = try make()
    try await store.remember(PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true))
    await service.stop()
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    var told = false
    while !told {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    close()
    await served
    #expect(states.all.allSatisfy { $0.viewer == nil })
  }

  @Test("the shared Mac's state says the picture or control is blocked for the session that hit it, and clears with it")
  func blocked() async throws {
    let hands = FakeHands(allowed: false)
    let screen = FakeScreen()
    let (service, store, clock, states) = try make(hands: hands, screen: screen)
    try await store.remember(
      PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true, mayControl: true)
    )
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    await eventually { states.last?.controlBlocked == true }
    #expect(states.last?.pictureBlocked == false)
    screen.stop(with: .screenRecordingOff)
    await eventually { states.last?.pictureBlocked == true }
    hands.allowed.withLock { $0 = true }
    // The clock probes and the next look at Accessibility, a second on.
    await eventually { clock.sleeping >= 2 }
    clock.advance(by: .seconds(1))
    await eventually { states.last?.controlBlocked == false }
    #expect(states.last?.pictureBlocked == true)
    await service.endSession()
    #expect(states.last?.pictureBlocked == false)
    #expect(states.last?.controlBlocked == false)
    close()
    await served
  }

  @Test("a notice a session sends while it says goodbye, once ended here, marks nothing blocked")
  func blockedAfterEnd() async throws {
    let hands = FakeHands()
    let (service, store, clock, states) = try make(hands: hands)
    try await store.remember(
      PairedMac(name: "Home", address: nil, key: viewerKey, mayConnectHere: true, mayControl: true)
    )
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let served: Void = service.serve(host)
    _ = try await Admission.enter(viewer, calling: "work", as: "Home", knowsMac: true, pause: ManualClock.never) {
      _ in true
    }
    // The probes wait on the clock, and the next look at Accessibility a second on.
    await eventually { clock.sleeping >= 2 }
    clock.advance(by: .milliseconds(600))
    hands.allowed.withLock { $0 = false }
    await service.endSession()
    // Ended, the session says goodbye and gives the viewer half a second, while Accessibility is looked at again.
    await eventually { clock.sleeping >= 3 }
    clock.advance(by: .milliseconds(400))
    var heard = false
    while !heard {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      heard = notice == .accessibilityOff
    }
    close()
    await served
    #expect(states.all.allSatisfy { $0.viewer != nil || !$0.controlBlocked })
  }

  // Each session gets a screen of its own, unless the test hands one in.
  private func make(hands: FakeHands = FakeHands(), screen: FakeScreen? = nil) throws -> (
    HostService, PairedMacsStore, ManualClock, Recorder<HostState>
  ) {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let identity = try #require(
      SecKeyCreateRandomKey(attributes as CFDictionary, nil)
        .flatMap { Identity(privateKey: $0, name: "work", counter: .unsaved()) }
    )
    let store = PairedMacsStore(keeping: .unsaved(), seal: TestSeal.make())
    let clock = ManualClock()
    let states = Recorder<HostState>()
    let service = HostService(
      identity: identity,
      name: "work",
      store: store,
      clock: clock,
      capturing: { _ in (screen ?? FakeScreen()).capturing },
      posting: { hands.posting },
      report: { states.record($0) }
    )
    return (service, store, clock, states)
  }

  private func waitForRequest(_ states: Recorder<HostState>) async throws -> String {
    await eventually { states.last?.request != nil }
    return try #require(states.last?.request?.code.digits)
  }
}
