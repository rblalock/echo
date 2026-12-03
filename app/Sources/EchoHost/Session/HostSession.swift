import EchoLink
import EchoWire

/// One viewer's session on this Mac, from the moment it is let in until it leaves: the displays, the picture for
/// what the viewer shows, its acknowledgements, its input, clock replies, and this Mac's own clock probes, which time
/// the path for the picture's pacing.
///
/// Each lane has one reader for the session's life, and the control lane's reader never waits on the screen, so a
/// clock probe is answered the moment it arrives.
enum HostSession {
  private static let recheck = Duration.seconds(1)
  // Four probes a second: enough to follow a path that changes within a second, a few dozen bytes each.
  private static let probeEvery = Duration.milliseconds(250)
  // A frame the link took only after this long found its queue full: handing one over takes 0–3 ms while the link
  // keeps up (isswork to this Mac, 2.4 GHz Wi-Fi), and 60–310 ms in the seconds its delay spiked.
  private static let blockedAfter: UInt64 = 20_000_000
  // How long the viewer is given to close after it is told the session ended, so the notice isn't cut off.
  static let goodbye = Duration.milliseconds(500)

  /// Serves the viewer until the link ends.
  ///
  /// - Parameters:
  ///   - link: The viewer's link.
  ///   - capturing: This Mac's screen.
  ///   - posting: This Mac's input.
  ///   - mayControl: Whether the person here let this viewer control the Mac, or only watch.
  ///   - pause: Waits between checks of Accessibility, and for the viewer to close; the clock's sleep outside tests.
  ///   - ended: Finishes when this Mac ends the session (Stop, Forget, a newer session, sharing off): input stops for
  ///     good and the picture stops at once, then the viewer is told, on lanes still open, and given a moment to close.
  /// - Throws: ``LinkError/closed`` when the viewer leaves, ``LinkError/garbled`` when it sends what only this Mac may.
  static func run(
    _ link: Link,
    capturing: Capturing,
    posting: Posting,
    mayControl: Bool,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    ended: AsyncStream<Void> = AsyncStream { _ in }
  ) async throws(LinkError) {
    // Whether input is posted now: set once a second by `followAccessibility`, read for every event.
    let allowed = InputGate(mayControl && posting.mayControl())
    let (viewports, show) = AsyncStream<Viewport>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let (copies, copy) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let why: LinkError
    do {
      try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask { try await describe(capturing, on: link, pause: pause) }
        group.addTask { try await control(link, capturing, show: { show.yield($0) }) }
        group.addTask { try await start(viewports, capturing, posting, on: link, ended: allowed) }
        group.addTask { try await input(link, capturing, posting, allowed: allowed) { copy.yield() } }
        group.addTask { try await clipboard(copies, posting, on: link) }
        group.addTask {
          try await followAccessibility(link, posting, mayControl: mayControl, allowed: allowed, pause: pause)
        }
        group.addTask { try await send(capturing, on: link) }
        group.addTask { try await probe(link, pause: pause) }
        group.addTask { try await forward(capturing.notices, on: link) }
        group.addTask { try await locks(posting.locks, on: link) }
        group.addTask { try await end(when: ended, link, capturing, posting, allowed: allowed, pause: pause) }
        defer { group.cancelAll() }
        while try await group.next() != nil {}
      }
      why = .closed
    } catch let error as LinkError {
      why = error
    } catch {
      why = .closed
    }
    show.finish()
    copy.finish()
    await posting.finish()
    await capturing.finish()
    throw why
  }

  private static func probe(
    _ link: Link,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(LinkError) {
    var id: UInt32 = 0
    while (try? await pause(probeEvery)) != nil {
      id &+= 1
      try await link.control.send(.clockProbe(ClockProbe(id: id, sent: HostTime.now())))
    }
  }

  // The displays go first, and again whenever they change. A first listing that fails for a reason other than Screen
  // Recording, which needs Echo reopened, is tried again every `recheck`, so the viewer gets them once it works.
  private static func describe(
    _ capturing: Capturing,
    on link: Link,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(LinkError) {
    while try await describeOnce(capturing, on: link) == .pictureFailed {
      guard (try? await pause(recheck)) != nil else {
        return
      }
    }
    for await _ in capturing.displayChanges {
      _ = try await describeOnce(capturing, on: link)
    }
  }

  // Sends the displays, or the notice of why they couldn't be listed, which it returns.
  private static func describeOnce(_ capturing: Capturing, on link: Link) async throws(LinkError) -> Notice? {
    switch await Result(catching: capturing.displays) {
    case .success(let displays):
      try await link.control.send(.displays(displays))
      return nil
    case .failure(let error):
      let notice = notice(for: error)
      try await link.control.send(.notice(notice))
      return notice
    }
  }

  private static func control(
    _ link: Link,
    _ capturing: Capturing,
    show: @escaping @Sendable (Viewport) -> Void
  ) async throws(LinkError) {
    while true {
      switch try await link.control.receive() {
      case .viewport(let viewport):
        show(viewport)
      case .keyFrameRequest(let request):
        capturing.keyFrame(request.generation)
      case .clockProbe(let probe):
        let received = HostTime.now()
        let reply = ClockReply(answering: probe, received: received, replied: HostTime.now())
        try await link.control.send(.clockReply(reply))
      case .clockReply(let reply):
        // The round trip on this Mac's clock alone, less the moment the viewer held the probe.
        let now = HostTime.now()
        let held = reply.replied &- reply.received
        if now >= reply.sent, now - reply.sent >= held {
          capturing.probed(now - reply.sent - held, now)
        }
      // What only this Mac sends, and pairing, which a viewer may send but only before the session: neither has a
      // place here, which the sender alone can't say.
      case .hello, .pairCommit, .pairReveal, .welcome, .pairValue, .pairResult, .displays, .streamStarted, .notice,
        .clipboard:
        throw .garbled
      }
    }
  }

  // The newest viewport wins: a resize that comes while the picture is starting replaces any that waits. Once the
  // session is ended from here, none starts the picture again.
  private static func start(
    _ viewports: AsyncStream<Viewport>,
    _ capturing: Capturing,
    _ posting: Posting,
    on link: Link,
    ended: InputGate
  ) async throws(LinkError) {
    for await viewport in viewports where !ended.isWithdrawn {
      switch await Result(catching: { () async throws(HostError) in try await capturing.start(viewport) }) {
      case .success(let started):
        posting.show(started.display)
        try await link.control.send(.streamStarted(started))
      case .failure(let error):
        Log.picture.error("The picture didn't start: \(String(describing: error), privacy: .public)")
        try await link.control.send(.notice(notice(for: error)))
      }
    }
  }

  // Acknowledgements are stamped here, as they arrive, and input is handed to the poster without waiting on it, only
  // while this viewer may control and Echo may post here, and only when it didn't wait out a stall on the way. When
  // the viewer lets go, the person is leaving for their own Mac, so what was copied here goes with them, on its own
  // task so a long copy never holds input back.
  private static func input(
    _ link: Link,
    _ capturing: Capturing,
    _ posting: Posting,
    allowed: InputGate,
    onLetGo: @Sendable () -> Void
  ) async throws(LinkError) {
    var freshness = InputFreshness()
    while true {
      let message = try await link.input.receive()
      let arrived = HostTime.now()
      if case .frameAck(let ack) = message {
        capturing.acknowledged(ack, arrived)
        freshness.heard(ack, arrived: arrived)
        continue
      }
      guard allowed.isAllowed, freshness.admits(message, arrived: arrived) else {
        continue
      }
      posting.post(message)
      if case .letGo = message {
        onLetGo()
      }
    }
  }

  private static func clipboard(
    _ copies: AsyncStream<Void>,
    _ posting: Posting,
    on link: Link
  ) async throws(LinkError) {
    var told = false
    for await _ in copies {
      switch await posting.copied() {
      case .text(let text):
        try await link.control.send(.clipboard(text))
      case .notAllowed where !told:
        told = true
        try await link.control.send(.notice(.clipboardNotAllowed))
      default:
        break
      }
    }
  }

  // The viewer hears at once whether it may control: watch only, or not until Accessibility is on here; Accessibility
  // is checked again every second, so control comes back the moment the person turns it on.
  private static func followAccessibility(
    _ link: Link,
    _ posting: Posting,
    mayControl: Bool,
    allowed: InputGate,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(LinkError) {
    guard mayControl else {
      try await link.control.send(.notice(.watchOnly))
      return
    }
    var told = true
    repeat {
      let now = posting.mayControl()
      allowed.set(now)
      if now != told {
        told = now
        try await link.control.send(.notice(now ? .controlBack : .accessibilityOff))
      }
    } while (try? await pause(Self.recheck)) != nil && !Task.isCancelled
  }

  // Ended from here: nothing more is posted or shown, held keys are let go, and then the viewer is told, while every
  // lane is still open, as a cancelled read would end its stream and the notice with it. Ending the group after the
  // goodbye cancels the readers.
  private static func end(
    when ended: AsyncStream<Void>,
    _ link: Link,
    _ capturing: Capturing,
    _ posting: Posting,
    allowed: InputGate,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(LinkError) {
    for await _ in ended {}
    guard !Task.isCancelled else {
      return
    }
    allowed.withdraw()
    await posting.finish()
    // Told before the stream stops, so a slow stop never holds the notice back. What other tasks send after it, the
    // viewer ignores: it leaves on the notice.
    try? await link.control.send(.notice(.ended))
    await capturing.finish()
    await awaitClose(of: link, within: goodbye, pause: pause)
    throw .closed
  }

  /// Tells a viewer the session ended, then gives it a moment to close: for one turned away before any session.
  ///
  /// - Parameters:
  ///   - link: The viewer's link.
  ///   - pause: The clock's sleep.
  static func sayGoodbye(on link: Link, pause: @escaping @Sendable (Duration) async throws -> Void) async {
    try? await link.control.send(.notice(.ended))
    await awaitClose(of: link, within: goodbye, pause: pause)
  }

  /// Waits until the viewer closes the link, or `limit` passes, whichever comes first.
  ///
  /// - Parameters:
  ///   - link: The link.
  ///   - limit: How long a viewer that doesn't close is given.
  ///   - pause: The clock's sleep.
  static func awaitClose(
    of link: Link,
    within limit: Duration,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async {
    await withTaskGroup(of: Void.self) { group in
      group.addTask { await link.untilClosed() }
      group.addTask { try? await pause(limit) }
      await group.next()
      group.cancelAll()
    }
  }

  private static func locks(_ locks: AsyncStream<Bool>, on link: Link) async throws(LinkError) {
    var last: Bool?
    for await locked in locks where locked != last {
      // An unlocked screen at the start is the usual case, and says nothing.
      if last != nil || locked {
        try await link.control.send(.notice(locked ? .locked : .unlocked))
      }
      last = locked
    }
  }

  private static func send(_ capturing: Capturing, on link: Link) async throws(LinkError) {
    var departures = DepartureTally()
    for await encoded in capturing.frames {
      var flags: FrameFlags = encoded.isKey ? .keyFrame : []
      if encoded.isSharpening {
        flags.insert(.sharpening)
      }
      guard
        let frame = Frame(
          id: encoded.id,
          generation: encoded.generation,
          flags: flags,
          qp: encoded.qp,
          capturedAt: encoded.capturedAt,
          encodedAt: encoded.encodedAt,
          parameterSets: encoded.parameterSets,
          units: encoded.units
        )
      else {
        Log.picture.error("A frame too large for the wire was dropped")
        capturing.dropped(encoded.id)
        continue
      }
      let handing = HostTime.now()
      try await link.video.send(frame)
      let handed = HostTime.now()
      if handed - handing >= Self.blockedAfter {
        capturing.blocked(handed)
      }
      departures.left(encodedAt: encoded.encodedAt, handing: handing, handed: handed)
      if let line = departures.line(at: handed) {
        Log.picture.notice("Left: \(line, privacy: .public)")
      }
    }
  }

  private static func forward(_ notices: AsyncStream<Notice>, on link: Link) async throws(LinkError) {
    for await notice in notices {
      try await link.control.send(.notice(notice))
    }
  }

  private static func notice(for error: HostError) -> Notice {
    error == .screenRecordingOff ? .screenRecordingOff : .pictureFailed
  }
}
