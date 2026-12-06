import EchoLink
import EchoWire
import Synchronization

/// One viewer's session on this Mac, from the moment it is let in until it leaves: the displays, the picture for
/// what the viewer shows, its acknowledgements, its input, clock replies, this Mac's own clock probes, which time the
/// path for the picture's pacing and the side pace, what was copied here, and files going either way.
///
/// Each lane has one reader for the session's life, and the control lane's reader never waits on the screen, so a
/// clock probe is answered the moment it arrives.
enum HostSession {
  // What the viewer's primary button did, for the drag a press may begin here: down, up (or everything let go), or
  // carried out of the picture.
  private enum Press {
    case down
    case up
    case draggedOut
  }

  private static let recheck = Duration.seconds(1)
  // How many times, and how far apart, a drag the press carried out is looked for: the app there begins its drag a few
  // points into the moves before the pointer left, which may still be on their way to it. Not measured: a guess that
  // waits at most 200 ms.
  private static let dragLooks = 3
  private static let dragLookAgain = Duration.milliseconds(100)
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
  ///   - ended: Says when and how this Mac ends the session (Stop, Forget, a newer session, sharing off), a goodbye
  ///     when it finishes without saying: input stops for good, and the viewer is told on lanes still open, for at
  ///     most ``goodbye``; the picture stops alongside, never waiting on it, or, handing over, is left to `retire` for
  ///     the same viewer's next session.
  ///   - told: Hears each notice the session sends but the goodbye, once sent, so the shared Mac can say what it
  ///     can't give.
  ///   - landing: Where files the viewer drops arrive, and go; whatever is still arriving is thrown away as the
  ///     session ends, but for a drop cut short, which moves out to be held, and what was handed over stays kept.
  ///   - arrived: Told what arrived, for the banner: the first item's name and how many were dropped together.
  ///   - sent: Told what the viewer fetched, for the banner: the first item's name and how many were copied together.
  ///   - drops: What this Mac keeps of drops whose link was cut, across sessions; one for this session alone unless
  ///     given.
  ///   - fetches: What this Mac keeps of fetches whose link was cut, across sessions; one for this session alone unless
  ///     given.
  ///   - files: Where files copied here are read; the disk outside tests.
  ///   - paceWait: Waits between pieces of the files the viewer fetches, at the side pace; the clock's sleep outside
  ///     tests.
  ///   - dragWait: Waits before a drag the viewer's press carried out is looked for again; the clock's sleep outside
  ///     tests.
  ///   - retire: What becomes of the picture when the session ends without stopping it: stopped unless said, or kept
  ///     a moment for the same viewer coming back.
  ///   - after: Returns once the session this one replaced has let go of everything: nothing is posted before, so a
  ///     key it held is never let go after this one pressed it.
  /// - Throws: ``LinkError/closed`` when the viewer leaves, ``LinkError/garbled`` when it sends what only this Mac may.
  static func run(
    _ link: Link,
    capturing: Capturing,
    posting: Posting,
    mayControl: Bool,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    ended: AsyncStream<Closing>,
    told: @escaping @Sendable (Notice) async -> Void,
    landing: Landing = .refusing,
    arrived: @escaping @Sendable (String, Int) async -> Void = { _, _ in },
    sent: @escaping @Sendable (String, Int) async -> Void = { _, _ in },
    drops: HeldTransfers<HeldDrop>? = nil,
    fetches: HeldTransfers<Offered>? = nil,
    files: FileSource = .disk,
    paceWait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    dragWait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    retire: @escaping @Sendable (Capturing) async -> Void = { await $0.finish() },
    after: (@Sendable () async -> Void)? = nil
  ) async throws(LinkError) {
    // Whether input is posted now: set once a second by `followAccessibility`, read for every event.
    let allowed = InputGate(mayControl && posting.mayControl(), waiting: after != nil)
    let (viewports, show) = AsyncStream<Viewport>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let (copies, copy) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let (presses, press) = AsyncStream<Press>.makeStream()
    let (arriving, arrive) = AsyncStream<(SideStream<FileMessage>, Arrivals.Opening)>.makeStream()
    let (leaving, leave) = AsyncStream<(SideStream<FileMessage>, Offers.Opening)>.makeStream()
    let pacing = SidePacing()
    // Whether the end from here stopped the picture or left it to `retire` already.
    let pictureSettled = Mutex(false)
    // What QUIC believes of the path is read and logged in a task of its own, so a slow report never holds a probe up.
    let (healthAsks, askHealth) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let arrivals = Arrivals(
      viewer: link.peer,
      keeper: drops ?? HeldTransfers(pause: pause, discard: { $0.discard() }),
      landing: landing,
      posting: posting,
      gate: allowed,
      arrived: arrived
    )
    let offers = Offers(
      viewer: link.peer,
      keeper: fetches ?? HeldTransfers(pause: pause),
      pacing: pacing,
      gate: allowed,
      sideSent: capturing.sideSent,
      wait: paceWait,
      pause: pause,
      again: posting.again,
      files: files
    )
    let why: LinkError
    do {
      try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask { try await describe(capturing, on: link, pause: pause, told: told) }
        group.addTask { try await control(link, capturing, pacing, show: { show.yield($0) }) }
        group.addTask { try await start(viewports, capturing, posting, on: link, gate: allowed, told: told) }
        group.addTask {
          try await input(link, capturing, posting, allowed: allowed, onLetGo: { copy.yield() }) { press.yield($0) }
        }
        group.addTask { try await drags(presses, posting.drags, offers, gate: allowed, pause: dragWait, on: link) }
        group.addTask {
          try await clipboard(copies, posting, offers, files: files, gate: allowed, on: link, told: told)
        }
        group.addTask {
          try await followAccessibility(
            link,
            posting,
            mayControl: mayControl,
            allowed: allowed,
            pause: pause,
            told: told
          )
        }
        group.addTask { try await send(capturing, on: link) }
        group.addTask { try await probe(link, pause: pause) { askHealth.yield() } }
        group.addTask {
          for await _ in healthAsks {
            await logHealth(of: link)
          }
        }
        group.addTask { try await forward(capturing.notices, on: link, told: told) }
        group.addTask { try await locks(posting.locks, on: link, gate: allowed, told: told) }
        group.addTask {
          try await end(when: ended, link, capturing, posting, allowed: allowed, pause: pause) { closing in
            pictureSettled.withLock { $0 = true }
            if closing == .handOver {
              await retire(capturing)
            } else {
              await capturing.finish()
            }
          }
        }
        if let after {
          group.addTask {
            await after()
            allowed.open()
          }
        }
        group.addTask { await FileDoor.sort(link.fileStreams(), pause: pause, arriving: arrive, leaving: leave) }
        group.addTask { await arrivals.take(arriving) }
        group.addTask { await offers.serve(leaving, sent: sent) }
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
    // Unless the end from here dealt with it, the viewer may be back on a new link at once.
    if !pictureSettled.withLock({ $0 }) {
      await retire(capturing)
    }
    landing.folder.clear()
    throw why
  }

  private static func probe(
    _ link: Link,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    askHealth: @Sendable () -> Void
  ) async throws(LinkError) {
    var id: UInt32 = 0
    while (try? await pause(ProbeBeat.interval)) != nil {
      id &+= 1
      try await link.control.send(.clockProbe(ClockProbe(id: id, sent: HostTime.now())))
      if ProbeBeat.logsHealth(id) {
        askHealth()
      }
    }
  }

  private static func logHealth(of link: Link) async {
    if let health = await link.health() {
      Log.sharing.notice("Link: \(health.logLine, privacy: .public)")
    }
  }

  // The displays go first, and again whenever they change. A listing with no display, or one that fails for a reason
  // other than Screen Recording, which needs Echo reopened, is tried again every `recheck` until the viewer has a
  // display to show, and the viewer is told again only when what it finds differs. macOS 26.2 lists no display while it
  // sleeps, as with the lid closed, and a session begun then saw no change as it woke, so it never got its picture.
  private static func describe(
    _ capturing: Capturing,
    on link: Link,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    var changes = capturing.displayChanges.makeAsyncIterator()
    repeat {
      var said: Result<Displays, HostError>?
      while true {
        let listing = await Result(catching: capturing.displays)
        if listing != said {
          try await tell(listing, on: link, told: told)
          said = listing
        }
        guard !settles(listing) else {
          break
        }
        guard (try? await pause(recheck)) != nil else {
          return
        }
      }
    } while await changes.next() != nil
  }

  // Sends the displays, or the notice of why they couldn't be listed.
  private static func tell(
    _ listing: Result<Displays, HostError>,
    on link: Link,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    switch listing {
    case .success(let displays):
      try await link.control.send(.displays(displays))
    case .failure(let error):
      try await say(notice(for: error), on: link, told: told)
    }
  }

  // Whether a listing needs no other: a display to show, or Screen Recording off, which only the person here can
  // change.
  private static func settles(_ listing: Result<Displays, HostError>) -> Bool {
    switch listing {
    case .success(let displays): !displays.list.isEmpty
    case .failure(let error): error == .screenRecordingOff
    }
  }

  private static func control(
    _ link: Link,
    _ capturing: Capturing,
    _ pacing: SidePacing,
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
        // The round trip on this Mac's clock alone, less the moment the viewer held the probe, for the side pace and,
        // on the picture's beat, the picture; and the way there, across the two clocks, which only differences make
        // sense of.
        let now = HostTime.now()
        let held = reply.replied &- reply.received
        if now >= reply.sent, now - reply.sent >= held {
          let roundTrip = now - reply.sent - held
          pacing.heard(.nanoseconds(Int64(clamping: roundTrip)), at: now)
          if ProbeBeat.timesPicture(reply.id) {
            capturing.probed(roundTrip, reply.received &- reply.sent, now)
          }
        }
      // What only this Mac sends, and pairing, which a viewer may send but only before the session: neither has a
      // place here, which the sender alone can't say.
      case .hello, .pairCommit, .pairReveal, .welcome, .pairValue, .pairResult, .displays, .streamStarted, .notice,
        .clipboard, .filesOffered, .dragOffered:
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
    gate: InputGate,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    for await viewport in viewports where !gate.isWithdrawn {
      switch await Result(catching: { () async throws(HostError) in try await capturing.start(viewport) }) {
      case .success(let started):
        posting.show(started.display)
        try await link.control.send(.streamStarted(started))
      case .failure(let error):
        Log.picture.error("The picture didn't start: \(String(describing: error), privacy: .public)")
        try await say(notice(for: error), on: link, told: told)
      }
    }
  }

  // Acknowledgements are stamped here, as they arrive, and input is handed to the poster without waiting on it, only
  // while this viewer may control and Echo may post here, and only when it didn't wait out a stall on the way. When
  // the viewer lets go, the person is leaving for their own Mac, so what was copied here goes with them, on its own
  // task so a long copy never holds input back; and what the primary button does goes to the drag it may begin, the
  // same way.
  private static func input(
    _ link: Link,
    _ capturing: Capturing,
    _ posting: Posting,
    allowed: InputGate,
    onLetGo: @Sendable () -> Void,
    onPress: @Sendable (Press) -> Void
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
      // An up goes to the drag a press may begin whether it is posted or not, as a press must never outlive it.
      switch message {
      case .letGo:
        onPress(.up)
      case .click(let click) where click.button == Click.primary && !click.down:
        onPress(.up)
      default:
        break
      }
      guard allowed.isAllowed, freshness.admits(message, arrived: arrived) else {
        continue
      }
      posting.post(message)
      switch message {
      case .letGo:
        onLetGo()
      case .click(let click) where click.button == Click.primary && click.down:
        onPress(.down)
      case .draggedOut:
        onPress(.draggedOut)
      default:
        break
      }
    }
  }

  // A drag here is offered as the viewer's pointer leaves the picture, once a press, only when it began under that
  // press, as ``DragPress`` and ``DragGate`` say; one not begun yet is looked for again a moment later.
  private static func drags(
    _ presses: AsyncStream<Press>,
    _ looking: DragLook,
    _ offers: Offers,
    gate: InputGate,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    on link: Link
  ) async throws(LinkError) {
    var press = DragPress()
    for await moment in presses {
      switch moment {
      case .down:
        press.down(count: await looking.count(), stops: gate.stops)
      case .up:
        press.up()
      case .draggedOut:
        var named = await looking.named()
        for _ in 1..<dragLooks where DragGate.mayYetBegin(named, pressed: press.pressed(stops: gate.stops)) {
          try? await pause(dragLookAgain)
          named = await looking.named()
        }
        let pressed = press.pressed(stops: gate.stops)
        guard let files = DragGate.offered(named, pressed: pressed, mayControl: gate.isAllowed, locked: gate.isLocked)
        else {
          continue
        }
        press.offered()
        if let message = await offers.stand(drag: files) {
          try await link.control.send(.dragOffered(message))
        }
      }
    }
  }

  // What was copied here goes as the viewer lets go: text as it is, files or a picture as an offer the viewer may
  // fetch, only while it may control this Mac and the screen isn't locked; until then such a copy waits on the
  // clipboard. Any newer copy withdraws the offer standing. Each notice of a copy that can't go is said once a
  // session.
  private static func clipboard(
    _ copies: AsyncStream<Void>,
    _ posting: Posting,
    _ offers: Offers,
    files: FileSource,
    gate: InputGate,
    on link: Link,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    var saidNotAllowed = false
    var saidUnreadable = false
    for await _ in copies {
      guard let copy = await posting.copied(OfferGate.offers(mayControl: gate.isAllowed, locked: gate.isLocked)) else {
        continue
      }
      // Only a copy that goes withdraws the offer standing: one macOS won't let this Mac read is still unseen.
      switch copy {
      case .text(let text):
        await offers.withdraw()
        try await link.control.send(.clipboard(text))
      case .notAllowed where !saidNotAllowed:
        saidNotAllowed = true
        try await say(.clipboardNotAllowed, on: link, told: told)
      case .files, .picture:
        await offers.withdraw()
        switch Offered.look(at: copy, files: files) {
        case .offered(let offered):
          if let message = await offers.stand(offered) {
            try await link.control.send(.filesOffered(message))
          }
        case .unreadable where !saidUnreadable:
          saidUnreadable = true
          try await say(.filesUnreadable, on: link, told: told)
        case .unreadable, .none:
          break
        }
      case .notAllowed:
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
    pause: @escaping @Sendable (Duration) async throws -> Void,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    guard mayControl else {
      try await say(.watchOnly, on: link, told: told)
      return
    }
    var said = true
    repeat {
      let now = posting.mayControl()
      allowed.set(now)
      if now != said {
        said = now
        try await say(now ? .controlBack : .accessibilityOff, on: link, told: told)
      }
    } while (try? await pause(recheck)) != nil && !Task.isCancelled
  }

  // Ended from here: input stops for good and held keys are let go. The goodbye is said while every lane is still open,
  // as a cancelled read would end its stream and the notice with it, with the picture stopping alongside: a link that
  // doesn't take the notice, as a stalled one doesn't, never keeps the capture running (one replaced so ran 30–40 s
  // longer). Handing over, the picture is kept for the next session before anything waits on the notice. Ending the
  // group then cancels the readers.
  private static func end(
    when ended: AsyncStream<Closing>,
    _ link: Link,
    _ capturing: Capturing,
    _ posting: Posting,
    allowed: InputGate,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    settlingPicture: @Sendable (Closing) async -> Void
  ) async throws(LinkError) {
    var closing = Closing.goodbye
    // Ended without saying how is a goodbye.
    for await next in ended {
      closing = next
      break
    }
    guard !Task.isCancelled else {
      return
    }
    allowed.withdraw()
    await posting.finish()
    // Handing over, the picture is kept first, so the next session finds it at once whatever the notice takes.
    async let settled: Void = settlingPicture(closing)
    // What other tasks send after it, the viewer ignores: it leaves on the notice.
    await within(goodbye, pause: pause) {
      try? await link.control.send(.notice(.ended))
    }
    await settled
    if closing == .goodbye {
      await awaitClose(of: link, within: goodbye, pause: pause)
    }
    throw .closed
  }

  /// Runs `work` for at most `limit`, then goes on without it: `work` must stop when cancelled, as a send and a wait
  /// on a stream do.
  ///
  /// - Parameters:
  ///   - limit: How long it is given.
  ///   - pause: The clock's sleep.
  ///   - work: The work.
  static func within(
    _ limit: Duration,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    _ work: @escaping @Sendable () async -> Void
  ) async {
    await withTaskGroup(of: Void.self) { group in
      group.addTask { await work() }
      group.addTask { try? await pause(limit) }
      await group.next()
      group.cancelAll()
    }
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
    await within(limit, pause: pause) {
      await link.untilClosed()
    }
  }

  private static func locks(
    _ locks: AsyncStream<Bool>,
    on link: Link,
    gate: InputGate,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    var last: Bool?
    for await locked in locks where locked != last {
      gate.lock(locked)
      // An unlocked screen at the start is the usual case, and says nothing.
      if last != nil || locked {
        try await say(locked ? .locked : .unlocked, on: link, told: told)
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
      if LinkEstimate.isBlocked(waited: handed - handing) {
        capturing.blocked(handed)
      }
      // The second before this frame: after a still spell it may have ended long before this frame began to leave.
      if let line = departures.line(at: handing) {
        Log.picture.notice("Left: \(line, privacy: .public)")
      }
      departures.left(encodedAt: encoded.encodedAt, handing: handing, handed: handed)
    }
  }

  private static func forward(
    _ notices: AsyncStream<Notice>,
    on link: Link,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    for await notice in notices {
      try await say(notice, on: link, told: told)
    }
  }

  // A notice for the viewer, which the shared Mac hears too once it is sent.
  private static func say(
    _ notice: Notice,
    on link: Link,
    told: @Sendable (Notice) async -> Void
  ) async throws(LinkError) {
    try await link.control.send(.notice(notice))
    await told(notice)
  }

  private static func notice(for error: HostError) -> Notice {
    error == .screenRecordingOff ? .screenRecordingOff : .pictureFailed
  }
}
