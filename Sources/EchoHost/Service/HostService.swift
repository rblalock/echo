import EchoLink
import EchoWire
import Foundation

/// Sharing this Mac: listens while sharing is on, lets in the Macs the person here allowed, and asks the person about
/// a Mac it doesn't know, one at a time and a few times a minute at most. It runs one viewer's session at a time; a
/// new one replaces it once let in.
public actor HostService {
  private struct Waiting {
    let number: Int
    let request: PairingRequest
    let answer: CheckedContinuation<Bool, Never>
    let expiry: Task<Void, Never>
  }

  private struct Current {
    let number: Int
    let key: KeyHash
    let showingPointer: Bool
    let end: AsyncStream<Closing>.Continuation
    // Finishes once the session has let go of everything it held.
    let letGo: AsyncStream<Void>
    // Finishes once the session has ended and its picture is stopped or kept.
    let done: AsyncStream<Void>
  }

  /// What the person chose beyond allowing a Mac.
  private struct Choice {
    let control: Bool
    let remember: Bool
  }

  // Enough for a mistyped name or a second try, too few to keep trying until the code matches another Mac's, or to
  // keep a prompt in the person's face.
  private static let triesPerMinute = 3
  private static let minute = Duration.seconds(60)
  // Stop holds through a viewer's whole retry window even if its notice was lost on a stalled link, so the Mac is
  // turned away rather than let back in.
  private static let stopHolds = Duration.seconds(120)

  private let identity: Identity
  // The name the next Mac to connect is welcomed with.
  private var name: String
  private let store: PairedMacsStore
  private let advert: Advert?
  private let pause: @Sendable (Duration) async throws -> Void
  private let elapsed: @Sendable () -> Duration
  private let capturing: @Sendable (_ showingPointer: Bool) -> Capturing
  private let posting: @Sendable () async -> Posting
  private let landing: @Sendable () -> Landing
  // Transfers whose link was cut, held for the same Mac to take up in its next session.
  private let drops: HeldTransfers<HeldDrop>
  private let fetches: HeldTransfers<Offered>
  private let report: @Sendable (HostState) -> Void
  private var state = HostState() {
    didSet {
      if state != oldValue {
        report(state)
      }
    }
  }
  private var connections = 0
  private var tries: [Duration] = []
  private var exchanging: Int?
  private var waiting: Waiting?
  private var choices: [Int: Choice] = [:]
  private var current: Current?
  private var stopping: [CheckedContinuation<Void, Never>] = []
  // Set once sharing is being turned off: a service is used once, so a Mac let in from then on is told it ended.
  private var sharingStops = false
  // Macs past admission whose serve hasn't finished: stop() waits for them too, so each is told before the task ends.
  private var letIn = 0
  // Macs the person here stopped, and when.
  private var stopped: [KeyHash: Duration] = [:]
  // The picture a session left running, a moment, for its viewer's next session.
  private var warm = WarmCapture()
  // How long a new session of the same viewer waits for the one it replaces to leave its picture: that takes a turn
  // or two once the old session's input has let go, so this only bounds one slow to end.
  private static let keptWait = Duration.milliseconds(500)
  // Sessions this Mac ended, by number, and when, so how long each took to finish is logged: one that keeps capturing
  // after it was replaced runs two pictures at once.
  private var ending: [Int: Duration] = [:]
  // When the last session ended, as its viewer may still be trying to come back (``IdleRule``).
  private var lastEnded: Duration?

  /// Creates the service, not yet listening.
  ///
  /// - Parameters:
  ///   - identity: This Mac's certificate.
  ///   - name: This Mac's name, as viewers show it.
  ///   - store: The paired Macs.
  ///   - advert: How this Mac shows itself on the local network, if at all.
  ///   - hidden: Echo's windows the picture leaves out: those showing another Mac, and the drop's panel.
  ///   - opening: The guard's opening for the drop's own events.
  ///   - arrivals: Echo's own folder where dropped files arrive, a folder for each session in it, and one where drops
  ///     the link cut wait to be taken up.
  ///   - kept: Echo's own folder where dropped files stay once handed over, for as long as ``KeptFolder`` keeps them.
  ///   - report: Called with every change, on no particular thread.
  public init(
    identity: Identity,
    name: String,
    store: PairedMacsStore,
    advert: Advert?,
    hidden: HiddenWindows,
    opening: DropOpening,
    arrivals: URL,
    kept: URL,
    report: @escaping @Sendable (HostState) -> Void
  ) {
    self.init(
      identity: identity,
      name: name,
      store: store,
      advert: advert,
      clock: ContinuousClock(),
      capturing: { pointer in Capturing.live(hiding: hidden, showingPointer: pointer) },
      posting: { await Posting.live(opening: opening, hidden: hidden) },
      landing: {
        Landing.live(
          at: arrivals.appending(path: UUID().uuidString, directoryHint: .isDirectory),
          holding: arrivals.appending(path: "Held", directoryHint: .isDirectory),
          keeping: kept
        )
      },
      report: report
    )
  }

  /// Throws away whatever dropped files a session left arriving, as when Echo quit before it ended, drops the link cut
  /// that wait to be taken up, and kept drops past their time: at launch.
  ///
  /// - Parameters:
  ///   - arrivals: Echo's own folder where dropped files arrive.
  ///   - kept: Echo's own folder where dropped files stay once handed over.
  public static func clearArrivals(_ arrivals: URL, kept: URL) {
    try? FileManager.default.removeItem(at: arrivals)
    // Unstructured: a walk of the kept folder that runs to its end on its own, so launch doesn't wait on the disk.
    Task.detached(priority: .utility) {
      KeptFolder.prune(kept, now: .now)
    }
  }

  init<C: Clock>(
    identity: Identity,
    name: String,
    store: PairedMacsStore,
    advert: Advert? = nil,
    clock: C,
    capturing: @escaping @Sendable (_ showingPointer: Bool) -> Capturing,
    posting: @escaping @Sendable () async -> Posting,
    landing: @escaping @Sendable () -> Landing = { .refusing },
    report: @escaping @Sendable (HostState) -> Void
  ) where C.Duration == Duration {
    self.identity = identity
    self.name = name
    self.store = store
    self.advert = advert
    let origin = clock.now
    pause = { try await clock.sleep(for: $0) }
    elapsed = { origin.duration(to: clock.now) }
    self.capturing = capturing
    self.posting = posting
    self.landing = landing
    drops = HeldTransfers(pause: pause, discard: { $0.discard() })
    fetches = HeldTransfers(pause: pause)
    self.report = report
  }

  /// Listens until cancelled; cancelling ends the session and a request still waiting.
  ///
  /// - Throws: ``LinkError/cantListen`` when the port can't be listened on, ``LinkError/closed`` once cancelled.
  public func run() async throws(LinkError) {
    defer {
      answer(false)
      endSession()
      forgetHeld()
      stopWarm()
    }
    // Any Mac may reach the hello: an unknown one is asked about, within the limit on tries.
    let listener = LinkListener(identity: identity, advert: advert)
    try await listener.run { [weak self] link in
      await self?.serve(link)
    }
  }

  /// This Mac's name changed: the next Mac to connect is welcomed with it. The local network's advert keeps the name it
  /// was registered with until sharing starts again.
  ///
  /// - Parameter name: This Mac's name, as viewers show it.
  public func rename(_ name: String) {
    self.name = name
  }

  /// The person's answer to the request showing `code`; an answer to any other request is ignored.
  ///
  /// - Parameters:
  ///   - allowed: Whether they allowed it.
  ///   - code: The code the person compared.
  ///   - control: Whether it may control this Mac too, or only watch.
  ///   - remember: Whether it connects without asking from now on.
  public func decide(_ allowed: Bool, code: String, control: Bool, remember: Bool) {
    guard let waiting, waiting.request.code.digits == code else {
      return
    }
    choices[waiting.number] = Choice(control: control, remember: remember)
    answer(allowed)
  }

  /// The person here clicked Stop: the session ends, and its Mac is turned away for a while, in case the notice
  /// never reached it.
  public func stopSession() {
    if let key = current?.key {
      stopped[key] = elapsed()
      forget(key)
      stopWarm(for: key)
    }
    endSession()
  }

  /// Ends the current session: the person here sees it end at once, as the viewer is told.
  public func endSession() {
    end(.goodbye)
  }

  // Ends the session running as `closing` says.
  private func end(_ closing: Closing) {
    guard let current else {
      return
    }
    if ending[current.number] == nil {
      ending[current.number] = elapsed()
    }
    current.end.yield(closing)
    current.end.finish()
    // Handing over, the same viewer's next session follows at once: this Mac's banner doesn't flicker for it.
    if closing == .goodbye {
      clearViewer()
    }
  }

  /// Closes the service for an app update if it is idle (``IdleRule``): no Mac is let in from then on, and sharing ends
  /// with the app.
  ///
  /// - Returns: Whether it closed, or when to ask again.
  public func closeIfIdle() async -> IdleAnswer {
    let dropsHeld = await !drops.isEmpty
    let fetchesHeld = await !fetches.isEmpty
    // Read after the waits above, with nothing between the check and closing.
    let busy = waiting != nil || exchanging != nil || current != nil || letIn > 0
    let answer = IdleRule.answer(busy: busy, holding: dropsHeld || fetchesHeld, lastEnded: lastEnded, now: elapsed())
    if answer == .closed {
      sharingStops = true
    }
    return answer
  }

  /// Ends the current session, telling the viewer, and returns once it is over: what turning sharing off does before
  /// it stops listening, so the viewer hears the session ended instead of trying to reconnect.
  public func stop() async {
    sharingStops = true
    stopWarm()
    await drops.close()
    await fetches.close()
    guard current != nil || letIn > 0 else {
      return
    }
    await withCheckedContinuation { finished in
      stopping.append(finished)
      endSession()
    }
  }

  /// A Mac may no longer open this one without asking, and its session ends if it is the one connected; one being let
  /// in as it is forgotten is turned away once in.
  ///
  /// - Parameter key: Its key's hash.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved.
  public func stopAllowing(_ key: KeyHash) async throws(LinkError) {
    try await store.stopAllowing(key)
    await drops.drop(key)
    await fetches.drop(key)
    stopWarm(for: key)
    if current?.key == key {
      endSession()
    }
  }

  /// Lets one connected Mac in, then runs its session until it ends.
  ///
  /// - Parameter link: The new link.
  func serve(_ link: Link) async {
    connections += 1
    let number = connections
    let known = await store.mac(with: link.peer)
      .flatMap { $0.mayConnectHere ? $0 : nil }
    let viewer: String
    do {
      viewer = try await Admission.admit(
        link,
        as: name,
        paired: known != nil,
        approval: approval(for: link, number),
        pause: pause
      )
    } catch {
      endExchange(number)
      choices[number] = nil
      Log.sharing.notice("A Mac wasn't let in: \(String(describing: error), privacy: .public)")
      // The refusal was the last thing sent: the viewer is given a moment to read it before the link goes.
      await HostSession.awaitClose(of: link, within: HostSession.goodbye, pause: pause)
      return
    }
    endExchange(number)
    letIn += 1
    defer {
      letIn -= 1
      settle()
    }
    // Allowed at the prompt just now: the person here chose to let it in, whatever Stop said before.
    if choices[number] != nil {
      stopped[link.peer] = nil
    }
    let control = known?.mayControl ?? choices.removeValue(forKey: number)?.control ?? false
    // A Mac renamed in Echo there is listed here by its new name, so what names it here, as "on …, forget …" there,
    // finds its row. A name that can't be saved leaves the old one listed; the Mac still gets in.
    if let known, known.name != viewer {
      try? await store.rename(known.key, to: viewer)
    }
    // Made before the checks below, so nothing waits between them and the session being registered.
    var posting = await posting()
    // Sharing turned off, or the Mac forgotten, while it was being let in.
    let still = await store.mac(with: link.peer)
    let forgotten = known != nil && still?.mayConnectHere != true
    let now = elapsed()
    stopped = stopped.filter { now - $0.value < Self.stopHolds }
    let isStopped = stopped[link.peer] != nil
    guard !sharingStops, !forgotten, !isStopped else {
      choices[number] = nil
      await posting.finish()
      await HostSession.sayGoodbye(on: link, pause: pause)
      return
    }
    // A viewer that can only watch, by its leave or because this Mac can't post without Accessibility, sees this Mac's
    // pointer; one that can control draws its own. A viewer that may control but chooses Watch sees none: the
    // pointer is set as the stream starts, for the session.
    let showingPointer = !(control && posting.mayControl())
    // The session running gives way, its picture kept for this one when it is the same viewer's with the same pointer.
    // This one is registered at once, so Stop, Forget, sharing off or a newer session reach it while it waits.
    let previous = current
    let closing = previous.map {
      HandoverRule.closing(($0.key, $0.showingPointer), for: link.peer, showingPointer: showingPointer)
    }
    end(closing ?? .goodbye)
    let (ended, end) = AsyncStream<Closing>.makeStream()
    let (letGo, lettingGo) = AsyncStream<Void>.makeStream()
    let (done, finished) = AsyncStream<Void>.makeStream()
    defer {
      lettingGo.finish()
      finished.finish()
    }
    let finishing = posting.finish
    posting.finish = {
      await finishing()
      lettingGo.finish()
    }
    current = Current(
      number: number,
      key: link.peer,
      showingPointer: showingPointer,
      end: end,
      letGo: letGo,
      done: done
    )
    state.viewer = viewer
    state.viewerKey = link.peer
    state.viewerMayControl = control
    if let previous {
      await HostSession.within(Self.keptWait, pause: pause) {
        for await _ in previous.done {}
      }
    }
    // Ended from here while it waited: it never starts, and ends as a session that ran does, so Stop and updates go on.
    guard ending[number] == nil else {
      await posting.finish()
      await HostSession.sayGoodbye(on: link, pause: pause)
      over(number)
      return
    }
    let (taken, unfit) = warm.take(for: link.peer, showingPointer: showingPointer)
    await unfit?.finish()
    let kept = taken?.handOver()
    let capturing = kept ?? capturing(showingPointer)
    Log.sharing.notice("A session started\(kept == nil ? "" : ", its picture kept running", privacy: .public)")
    let pause = pause
    // While a Mac watches, this one stays awake with its display on, or the picture would stop as it idled.
    let awake = ProcessInfo.processInfo.beginActivity(
      options: [.idleSystemSleepDisabled, .idleDisplaySleepDisabled],
      reason: "Another Mac is watching this one"
    )
    defer { ProcessInfo.processInfo.endActivity(awake) }
    // Stop, Forget, a newer session or sharing turned off ends it from here, through `ended`: the session stops
    // posting and showing at once and tells the viewer, so it ends the visit rather than connecting again.
    do throws(LinkError) {
      try await HostSession.run(
        link,
        capturing: capturing,
        posting: posting,
        mayControl: control,
        pause: pause,
        ended: ended,
        told: { [weak self] notice in await self?.noted(notice, number) },
        landing: landing(),
        arrived: { [weak self] name, count in await self?.transferred(name, count, .arrived, number) },
        sent: { [weak self] name, count in await self?.transferred(name, count, .sent, number) },
        drops: drops,
        fetches: fetches,
        paceWait: pause,
        retire: { [weak self] capturing in
          guard let self else {
            await capturing.finish()
            return
          }
          await self.keep(capturing, for: link.peer, showingPointer: showingPointer)
        },
        after: previous.map(\.letGo)
          .map { letGo in { @Sendable in for await _ in letGo {} } }
      )
    } catch {
      Log.sharing.notice("A session ended: \(String(describing: error), privacy: .public)")
    }
    over(number)
  }

  // A session over, however it ended: no longer the one running, unless a newer one took its place.
  private func over(_ number: Int) {
    if let since = ending.removeValue(forKey: number) {
      let took = (elapsed() - since) / .milliseconds(1)
      Log.sharing.notice("A session ended here finished \(Int(took), privacy: .public) ms after")
    }
    if current?.number == number {
      current = nil
      lastEnded = elapsed()
      clearViewer()
    }
  }

  // A picture its session left running is kept a moment for the same viewer, unless sharing is stopping, the viewer
  // was stopped or forgotten, or it can't be kept; whatever it took the place of, or whatever is still kept when its
  // time runs out, stops.
  private func keep(_ capturing: Capturing, for key: KeyHash, showingPointer: Bool) async {
    let allowed = await store.mac(with: key)?.mayConnectHere == true
    guard !sharingStops, stopped[key] == nil, allowed, let keeping = capturing.keep else {
      await capturing.finish()
      return
    }
    let kept = await keeping()
    let pause = pause
    // Unstructured: the keeping's time, cancelled once the picture is taken or stops.
    let timer = Task { [weak self] in
      guard (try? await pause(WarmCapture.keptFor)) != nil, !Task.isCancelled else {
        return
      }
      await self?.ranOut()
    }
    let replaced = warm.keep(kept, for: key, showingPointer: showingPointer, timer: timer)
    await replaced?.finish()
  }

  private func ranOut() async {
    let expired = warm.clear()
    await expired?.finish()
  }

  // Sharing stops, or the person here stops or forgets the viewer it was kept for: a kept picture stops too.
  private func stopWarm(for key: KeyHash? = nil) {
    guard let kept = key.map({ warm.clear(for: $0) }) ?? warm.clear() else {
      return
    }
    // Unstructured: a picture's stop from a path that can't wait, which runs to its end on its own.
    Task { await kept.finish() }
  }

  // Stop: what that Mac's transfers left is thrown away, and so is what its ended session hands over.
  private func forget(_ key: KeyHash) {
    let (drops, fetches) = (drops, fetches)
    // Unstructured: a hop to the keepers from Stop, which doesn't wait, that runs to its end on its own. It may come
    // before or after the ended session hands its transfer over: either way, nothing of it is kept.
    Task {
      await drops.drop(key)
      await fetches.drop(key)
    }
  }

  // Sharing is turned off: nothing is held from now, and what was is thrown away.
  private func forgetHeld() {
    let (drops, fetches) = (drops, fetches)
    // Unstructured: a hop to the keepers from the end of listening, which can't wait, that runs to its end on its own.
    Task {
      await drops.close()
      await fetches.close()
    }
  }

  private func clearViewer() {
    state.viewer = nil
    state.viewerKey = nil
    state.viewerMayControl = false
    state.pictureBlocked = false
    state.controlBlocked = false
    state.transferred = nil
  }

  // Files went one way or the other in the session running: the banner names them.
  private func transferred(_ name: String, _ count: Int, _ way: Transferred.Way, _ number: Int) {
    guard current?.number == number, state.viewer != nil else {
      return
    }
    let next = (state.transferred?.number ?? 0) + 1
    state.transferred = Transferred(name: name, count: count, way: way, number: next)
  }

  // What the session running told its viewer this Mac can't give, so the person here hears it too; a session already
  // replaced, or ended here and only saying goodbye, says nothing.
  private func noted(_ notice: Notice, _ number: Int) {
    guard current?.number == number, state.viewer != nil else {
      return
    }
    switch notice {
    case .screenRecordingOff:
      state.pictureBlocked = true
    case .accessibilityOff:
      state.controlBlocked = true
    case .controlBack:
      state.controlBlocked = false
    case .locked, .unlocked, .ended, .pictureFailed, .watchOnly, .clipboardNotAllowed, .filesUnreadable:
      break
    }
  }

  // Once no session runs and no Mac is still being let in or told goodbye, stop() returns.
  private func settle() {
    guard current == nil, letIn == 0 else {
      return
    }
    for finished in stopping {
      finished.resume()
    }
    stopping = []
  }

  private func approval(for link: Link, _ number: Int) -> Approval {
    Approval(
      begin: { [weak self] in await self?.begin(number) ?? false },
      ask: { [weak self] request in await self?.ask(request, number) ?? false },
      remember: { [weak self] name async throws(LinkError) in
        guard let self else {
          throw .closed
        }
        try await self.remember(name, key: link.peer, number)
      }
    )
  }

  private func begin(_ number: Int) -> Bool {
    let now = elapsed()
    tries.removeAll { $0 + Self.minute <= now }
    guard !sharingStops, exchanging == nil, tries.count < Self.triesPerMinute else {
      return false
    }
    tries.append(now)
    exchanging = number
    return true
  }

  private func endExchange(_ number: Int) {
    if exchanging == number {
      exchanging = nil
    }
  }

  private func remember(_ viewer: String, key: KeyHash, _ number: Int) async throws(LinkError) {
    guard let choice = choices[number], choice.remember else {
      return
    }
    do {
      let mac = PairedMac(name: viewer, address: nil, key: key, mayConnectHere: true, mayControl: choice.control)
      try await store.remember(mac)
    } catch {
      state.problem = error
      throw error
    }
  }

  private func ask(_ request: PairingRequest, _ number: Int) async -> Bool {
    guard waiting == nil else {
      return false
    }
    state.problem = nil
    return await withTaskCancellationHandler {
      await withCheckedContinuation { answer in
        // Unstructured: the request outlives this call; answering it cancels its expiry.
        let expiry = Task { [pause] in
          guard (try? await pause(Admission.decisionWindow)) != nil, !Task.isCancelled else {
            return
          }
          self.withdraw(request.code)
        }
        waiting = Waiting(number: number, request: request, answer: answer, expiry: expiry)
        state.request = request
      }
    } onCancel: {
      // Unstructured: cancellation arrives off the actor. The viewer left, so its own request is declined.
      Task { await self.withdraw(request.code) }
    }
  }

  private func withdraw(_ code: PairingCode) {
    if waiting?.request.code == code {
      answer(false)
    }
  }

  private func answer(_ allowed: Bool) {
    waiting?.expiry.cancel()
    waiting?.answer.resume(returning: allowed)
    waiting = nil
    state.request = nil
  }
}
