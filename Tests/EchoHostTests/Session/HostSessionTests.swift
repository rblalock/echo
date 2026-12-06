import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoHost

struct HostSessionTests {
  private let keys = (
    viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
    host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
  )

  // A key as a viewer sends it now: stamped, so it arrives fresh whatever the clock reads.
  private static func fresh(_ key: Key) -> InputMessage {
    let message = InputMessage.key(key)
    return message.stamped(HostTime.now())
  }

  // Whether a clock probe sent now is answered, which only a running session does.
  private static func answered(probe id: UInt32, on viewer: Link) async throws -> Bool {
    try await viewer.control.send(.clockProbe(ClockProbe(id: id, sent: 42)))
    while true {
      if case .clockReply(let reply) = try await viewer.control.receive(), reply.id == id {
        return true
      }
    }
  }

  @Test("a clock probe is answered with its id and send time, and times from this Mac's clock")
  func clockReply() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    try await viewer.control.send(.clockProbe(ClockProbe(id: 7, sent: 42)))
    var reply: ClockReply?
    while reply == nil {
      if case .clockReply(let answer) = try await viewer.control.receive() {
        reply = answer
      }
    }
    #expect(reply?.id == 7)
    #expect(reply?.sent == 42)
    close()
    _ = await session
  }

  @Test("a file the session has nowhere to land is refused, and the session goes on")
  func fileStreamEnded() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    // Answered once the session runs, so the stream comes to the session, not before it.
    #expect(try await Self.answered(probe: 7, on: viewer))
    let stream = try await viewer.openFileStream()
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 5, name: "notes.txt"))
    try? await stream.send(.offer(offer))
    #expect(try await stream.next() == .refuse(.cantUseFolder))
    #expect(try await stream.next() == nil)
    await stream.end()
    #expect(try await Self.answered(probe: 8, on: viewer))
    close()
    _ = await session
  }

  @Test("the displays go first, and again whenever they change")
  func displaysAgain() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    var described = 0
    while described < 2 {
      if case .displays = try await viewer.control.receive() {
        described += 1
        if described == 1 {
          screen.displaysChanged()
        }
      }
    }
    #expect(described == 2)
    close()
    _ = await session
  }

  @Test("ended from here, the viewer is told on open lanes, and a viewport sent during the goodbye starts nothing")
  func endedHere() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    let (ended, end) = AsyncStream<Closing>.makeStream()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: ended,
      told: { _ in }
    )
    end.finish()
    var told = false
    while !told {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    try? await viewer.control.send(.viewport(Viewport(display: 1, width: 800, height: 500)))
    close()
    _ = await session
    #expect(told)
    #expect(screen.starts.withLock { $0 } == 0)
  }

  @Test("ended from here on a link that doesn't take the goodbye, the picture stops without waiting for it")
  func goodbyeNeverHoldsThePicture() async throws {
    let (_, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let fault = LinkFault()
    let screen = FakeScreen()
    let (ended, end) = AsyncStream<Closing>.makeStream()
    async let session: Void? = try? HostSession.run(
      host.held(by: fault),
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: ended,
      told: { _ in }
    )
    fault.hold()
    end.yield(.goodbye)
    await eventually { screen.finished.withLock { $0 } }
    #expect(screen.finished.withLock { $0 })
    close()
    fault.release()
    _ = await session
  }

  @Test("handed over to the same viewer's next session, the picture is left running for it, the goodbye still told")
  func handedOver() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    let (ended, end) = AsyncStream<Closing>.makeStream()
    let retired = Mutex(0)
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: ended,
      told: { _ in },
      retire: { _ in retired.withLock { $0 += 1 } }
    )
    end.yield(.handOver)
    _ = await session
    var told = false
    while !told {
      guard case .notice(let notice) = try await viewer.control.receive() else {
        continue
      }
      told = notice == .ended
    }
    close()
    #expect(retired.withLock { $0 } == 1)
    #expect(!screen.finished.withLock { $0 })
  }

  @Test("nothing the viewer sends is posted until the session this one replaced has let go of everything")
  func inputWaitsForTheOldSession() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    let screen = FakeScreen()
    let (letGo, lettingGo) = AsyncStream<Void>.makeStream()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in },
      after: { for await _ in letGo {} }
    )
    // The lane is read in order: once the acknowledgement behind it is in, the key before it was judged.
    try await viewer.input.send(.key(try #require(Key(code: 1, down: true, modifiers: []))))
    try await viewer.input.send(.frameAck(FrameAck(id: 1, received: 1)))
    await eventually { screen.acknowledged.withLock { $0 } == 1 }
    #expect(hands.posted.withLock { $0 }.isEmpty)
    lettingGo.finish()
    var acknowledged = 1
    while hands.posted.withLock({ $0 }).isEmpty, acknowledged < 1_000 {
      try await viewer.input.send(.key(try #require(Key(code: 2, down: true, modifiers: []))))
      try await viewer.input.send(.frameAck(FrameAck(id: 1, received: 1)))
      acknowledged += 1
      await eventually { screen.acknowledged.withLock { $0 } == acknowledged }
    }
    guard case .key(let key) = hands.posted.withLock({ $0 }).first else {
      Issue.record("nothing posted once the old session let go")
      close()
      return
    }
    #expect(key.code == 2)
    close()
    _ = await session
  }

  @Test("a key frame the viewer asks for reaches the picture, for the stream it names")
  func keyFrameAsked() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    try await viewer.control.send(.keyFrameRequest(KeyFrameRequest(generation: 3)))
    await eventually { screen.keyFrames.withLock { $0 } == [3] }
    #expect(screen.keyFrames.withLock { $0 } == [3])
    close()
    _ = await session
  }

  @Test("a viewer that sends what only the shared Mac may ends its session, and the picture stops")
  func wrongSender() async throws {
    let (viewer, host, _) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    try await viewer.control.send(.notice(.locked))
    await #expect(throws: LinkError.garbled) {
      try await HostSession.run(
        host,
        capturing: screen.capturing,
        posting: FakeHands().posting,
        mayControl: true,
        pause: ManualClock.never,
        ended: AsyncStream { _ in },
        told: { _ in }
      )
    }
    #expect(screen.finished.withLock { $0 })
  }

  @Test("this Mac probes the viewer every 50 ms, and every fifth round trip reaches the picture's pacing")
  func probes() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    let clock = ManualClock()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: { try await clock.sleep(for: $0) },
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    var heard: [Int] = []
    var sent: ClockProbe?
    for _ in 0..<5 {
      // The probes and the Accessibility check wait on the clock, the probes again once each has gone.
      await eventually { clock.sleeping == 2 }
      clock.advance(by: .milliseconds(50))
      var probe: ClockProbe?
      while probe == nil {
        if case .clockProbe(let sent) = try await viewer.control.receive() {
          probe = sent
        }
      }
      let replied = try #require(probe)
      try await viewer.control.send(
        .clockReply(ClockReply(id: replied.id, sent: replied.sent, received: 7, replied: 7))
      )
      // The control lane is read in order, so a probe of the viewer's answered means the reply before it was read.
      _ = try await Self.answered(probe: replied.id, on: viewer)
      heard.append(screen.probes.withLock { $0.count })
      sent = replied
    }
    #expect(heard == [0, 0, 0, 0, 1])
    let last = try #require(sent)
    #expect(try #require(screen.probes.withLock { $0.first }) <= HostTime.now() - last.sent)
    close()
    _ = await session
  }

  @Test("the viewport starts the picture, frames go out in order, and every acknowledgement reaches the picture")
  func picture() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    guard case .displays = try await viewer.control.receive() else {
      Issue.record("no displays")
      return
    }
    try await viewer.control.send(.viewport(Viewport(display: 1, width: 1728, height: 1117)))
    guard case .streamStarted(let started) = try await viewer.control.receive() else {
      Issue.record("no stream")
      return
    }
    #expect(started.width == 1728)
    screen.send(isKey: true)
    screen.send(isKey: false)
    let first = try await viewer.video.receive()
    let second = try await viewer.video.receive()
    #expect(first.flags == .keyFrame)
    #expect(second.id == first.id + 1)
    try await viewer.input.send(.frameAck(FrameAck(id: first.id, received: 1)))
    await eventually { screen.acknowledged.withLock { $0 } == 1 }
    close()
    _ = await session
  }

  @Test("a frame too large for the wire is dropped and the picture is told, so it never waits for it")
  func tooLarge() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    screen.send(isKey: true, units: Data(count: Lane.video.longest + 1))
    screen.send(isKey: true)
    let next = try await viewer.video.receive()
    #expect(screen.dropped.withLock { $0 } == [next.id - 1])
    close()
    _ = await session
  }

  @Test("a picture that stops after it started is reported to the viewer")
  func stopped() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    screen.stop(with: .pictureFailed)
    var notice: Notice?
    while notice == nil {
      if case .notice(let sent) = try await viewer.control.receive() {
        notice = sent
      }
    }
    #expect(notice == .pictureFailed)
    close()
    _ = await session
  }

  @Test("the viewer's input is posted in order, and the poster is finished, letting go, when the session ends")
  func input() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    // Stamped as a viewer stamps them, so they arrive fresh whatever the clock reads.
    let key = InputMessage.key(try #require(Key(code: 1, down: true, modifiers: .command)))
      .stamped(HostTime.now())
    try await viewer.input.send(key)
    let click = InputMessage.click(try #require(Click(button: 0, down: true, count: 1, x: 1, y: 2)))
      .stamped(HostTime.now())
    try await viewer.input.send(click)
    await eventually { hands.posted.withLock { $0.count } == 2 }
    #expect(hands.posted.withLock { $0 } == [key, click])
    close()
    _ = await session
    #expect(hands.finished.withLock { $0 })
  }

  @Test("input that waited out a stall isn't posted, but the key going up is, so nothing stays down")
  func stalled() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    let now = HostTime.now()
    let fresh = InputMessage.key(try #require(Key(code: 1, down: true, modifiers: [])))
      .stamped(now)
    let late = InputMessage.key(try #require(Key(code: 2, down: true, modifiers: [])))
      .stamped(now &- 5_000_000_000)
    let up = InputMessage.key(try #require(Key(code: 2, down: false, modifiers: [])))
      .stamped(now &- 5_000_000_000)
    for message in [fresh, late, up] {
      try await viewer.input.send(message)
    }
    await eventually { hands.posted.withLock { $0.count } == 2 }
    #expect(hands.posted.withLock { $0 } == [fresh, up])
    close()
    _ = await session
  }

  @Test("without leave to control this Mac, input is dropped and the viewer is told once")
  func notAllowed() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands(allowed: false)
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    let key = try #require(Key(code: 1, down: true, modifiers: []))
    try await viewer.input.send(Self.fresh(key))
    try await viewer.input.send(Self.fresh(key))
    var notices: [Notice] = []
    while notices.isEmpty {
      if case .notice(let notice) = try await viewer.control.receive() {
        notices.append(notice)
      }
    }
    #expect(notices == [.accessibilityOff])
    #expect(
      hands.posted.withLock { $0 }
        .isEmpty
    )
    close()
    _ = await session
  }

  @Test("a viewer let to watch only has its input dropped, and is told so once")
  func watchOnly() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: false,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    let key = try #require(Key(code: 1, down: true, modifiers: []))
    try await viewer.input.send(Self.fresh(key))
    try await viewer.input.send(Self.fresh(key))
    var notices: [Notice] = []
    while notices.isEmpty {
      if case .notice(let notice) = try await viewer.control.receive() {
        notices.append(notice)
      }
    }
    #expect(notices == [.watchOnly])
    #expect(
      hands.posted.withLock { $0 }
        .isEmpty
    )
    close()
    _ = await session
  }

  @Test("control that comes back is reported without waiting for input, so the viewer can take control again")
  func controlBack() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands(allowed: false)
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: { _ in await Task.yield() },
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    let key = try #require(Key(code: 1, down: true, modifiers: []))
    try await viewer.input.send(Self.fresh(key))
    var notices: [Notice] = []
    while notices.count < 1 {
      if case .notice(let notice) = try await viewer.control.receive() {
        notices.append(notice)
      }
    }
    hands.allowed.withLock { $0 = true }
    while notices.count < 2 {
      if case .notice(let notice) = try await viewer.control.receive() {
        notices.append(notice)
      }
    }
    #expect(notices == [.accessibilityOff, .controlBack])
    close()
    _ = await session
  }

  @Test("a screen locked at the start, and its unlocking, are reported; an unlocked start says nothing")
  func locks() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    hands.lock(true)
    hands.lock(false)
    var notices: [Notice] = []
    while notices.count < 2 {
      if case .notice(let notice) = try await viewer.control.receive() {
        notices.append(notice)
      }
    }
    #expect(notices == [.locked, .unlocked])
    close()
    _ = await session
  }

  @Test("what was copied here goes to a viewer that lets go; when macOS would ask first, the viewer hears so once")
  func clipboard() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    let text = try #require(ClipboardText("from the shared Mac"))
    hands.copies.withLock { $0 = [.text(text), .notAllowed, .notAllowed] }
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    var received: [ControlMessage] = []
    for _ in 0..<3 {
      let left = hands.copies.withLock { $0.count }
      try await viewer.input.send(.letGo(LetGo()))
      await eventually { hands.copies.withLock { $0.count } < left }
    }
    try await viewer.control.send(.clockProbe(ClockProbe(id: 7, sent: 1)))
    while true {
      let message = try await viewer.control.receive()
      if case .clockReply = message {
        break
      }
      if case .clipboard = message {
        received.append(message)
      } else if case .notice = message {
        received.append(message)
      }
    }
    #expect(received == [.clipboard(text), .notice(.clipboardNotAllowed)])
    close()
    _ = await session
  }

  @Test("a viewer let to watch only never gets what was copied here")
  func clipboardWatchOnly() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let hands = FakeHands()
    let text = try #require(ClipboardText("secret"))
    hands.copies.withLock { $0 = [.text(text)] }
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: hands.posting,
      mayControl: false,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    try await viewer.input.send(.letGo(LetGo()))
    var message = try await viewer.control.receive()
    while case .displays = message {
      message = try await viewer.control.receive()
    }
    #expect(message == .notice(.watchOnly))
    #expect(hands.copies.withLock { $0.count } == 1)
    close()
    _ = await session
  }

  @Test("a viewer let to watch only hears so at once, before it sends anything")
  func watchOnlyAtStart() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    async let session: Void? = try? HostSession.run(
      host,
      capturing: FakeScreen().capturing,
      posting: FakeHands().posting,
      mayControl: false,
      pause: ManualClock.never,
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    var notice: Notice?
    while notice == nil {
      if case .notice(let received) = try await viewer.control.receive() {
        notice = received
      }
    }
    #expect(notice == .watchOnly)
    close()
    _ = await session
  }

  @Test("a session tells its service each notice it sends, once sent")
  func tellsService() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    let told = Mutex<[Notice]>([])
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands(allowed: false).posting,
      mayControl: true,
      pause: ManualClock.never,
      ended: AsyncStream { _ in }
    ) { notice in
      told.withLock { $0.append(notice) }
    }
    screen.stop(with: .screenRecordingOff)
    var sent: Set<Notice> = []
    while sent.count < 2 {
      if case .notice(let notice) = try await viewer.control.receive() {
        sent.insert(notice)
      }
    }
    await eventually { told.withLock { $0.count } == 2 }
    #expect(sent == [.screenRecordingOff, .accessibilityOff])
    #expect(Set(told.withLock { $0 }) == sent)
    close()
    _ = await session
  }

  @Test("a first listing of the displays that fails is tried again, so the viewer gets them once it works")
  func listedAgain() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    screen.failedListings.withLock { $0 = 1 }
    let clock = ManualClock()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: { try await clock.sleep(for: $0) },
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    var failed = false
    while !failed {
      if case .notice(.pictureFailed) = try await viewer.control.receive() {
        failed = true
      }
    }
    await eventually { clock.sleeping >= 2 }
    clock.advance(by: .seconds(1))
    var listed = false
    while !listed {
      if case .displays = try await viewer.control.receive() {
        listed = true
      }
    }
    close()
    _ = await session
    #expect(listed)
  }

  @Test("a listing with no display, as while the display sleeps, is tried again until the viewer has one to show")
  func listedUntilShown() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
    let screen = FakeScreen()
    screen.emptyListings.withLock { $0 = 2 }
    let clock = ManualClock()
    async let session: Void? = try? HostSession.run(
      host,
      capturing: screen.capturing,
      posting: FakeHands().posting,
      mayControl: true,
      pause: { try await clock.sleep(for: $0) },
      ended: AsyncStream { _ in },
      told: { _ in }
    )
    // Asleep at the start for two listings, then again after a change, as when the lid closes during a session: each
    // time the display comes once the listing is tried again, a second on, and a try that finds the same says nothing.
    // Its wait joins the probes' and Accessibility's.
    var listings = [try await Self.listing(on: viewer)]
    for _ in 0..<2 {
      await eventually { clock.sleeping == 3 }
      try #require(clock.sleeping == 3)
      clock.advance(by: .seconds(1))
    }
    listings.append(try await Self.listing(on: viewer))
    screen.emptyListings.withLock { $0 = 1 }
    screen.displaysChanged()
    listings.append(try await Self.listing(on: viewer))
    await eventually { clock.sleeping == 3 }
    try #require(clock.sleeping == 3)
    clock.advance(by: .seconds(1))
    listings.append(try await Self.listing(on: viewer))
    #expect(listings == [0, 1, 0, 1])
    close()
    _ = await session
  }

  // The number of displays in the next listing the viewer gets.
  private static func listing(on viewer: Link) async throws -> Int {
    while true {
      if case .displays(let displays) = try await viewer.control.receive() {
        return displays.list.count
      }
    }
  }
}
