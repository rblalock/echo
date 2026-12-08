import EchoLink
import EchoWire
import Foundation
import Synchronization

/// The files and pictures the other Mac offers in one visit, fetched one at a time on the link of the session that
/// offered them: what ``BringRule`` brings comes by itself, what it asks about waits for Bring, and a newer offer takes
/// the place of one waiting. What comes is checked by ``TakeGate`` and ``FileIntake``, kept, and put on this Mac's
/// clipboard, or shown in Finder when something was copied here since. Offer numbers are counted in a session: one from
/// a session that ended is never fetched, and an offer waiting when the link drops ends with it. A fetch the link cuts
/// is kept, with what came of it, and goes on from where it stopped on the visit's next session, as ``CutRule`` says.
/// What a drag out of the picture carries is fetched once a place on this Mac takes the drop, ahead of any copy
/// waiting, and handed to the drag's promises rather than the clipboard; a drag the link cuts isn't kept, as the place
/// it was dropped on stops waiting.
public actor Fetches {
  /// One session's turn at fetching: what it offers is fetched only on its own link.
  public struct Session: Equatable, Sendable {
    fileprivate let number: Int
  }

  // What a fetch takes: a copy, as it was offered, or a drag, with where what came goes.
  private enum Taken {
    case copied(FilesOffered)
    case dragged(DragOffered, DragDelivery)
  }

  private struct Wanted {
    let taken: Taken
    // The clipboard's change count as this Mac let go, or as Bring was pressed, which tells a copy made here since.
    let since: Int
    // Whether the person asked for it, with Bring or a drag, rather than it coming by itself.
    let asked: Bool
    // The offer a drag's transfer began with, which counts its bytes only then.
    var begun: FileOffer?

    var id: UInt32 {
      switch taken {
      case .copied(let offered): offered.id
      case .dragged(let drag, _): drag.id
      }
    }

    var bytes: UInt64 {
      report(.asking).bytes
    }

    func report(_ stage: FetchReport.Stage) -> FetchReport {
      switch taken {
      case .copied(let offered): FetchReport(offered, stage: stage)
      case .dragged(let drag, _): FetchReport(drag, counted: begun, stage: stage)
      }
    }

    // The same, its transfer begun with `offer`.
    func begun(with offer: FileOffer) -> Wanted {
      var wanted = self
      wanted.begun = offer
      return wanted
    }
  }

  // Where what comes is written: a picture into memory, files into a folder of their own.
  private enum Into {
    case memory(HeldPicture)
    case folder(FileStore, URL)

    var store: FileStore {
      switch self {
      case .memory(let picture): picture.store
      case .folder(let store, _): store
      }
    }
  }

  // The other Mac's first answer to a fetch, unless the person cancelled first or it didn't come in time.
  private enum Answer {
    case message(FileMessage?)
    case cancelled
    case late
    case dropped
  }

  // A fetch the link cut: what was wanted, the offer it came as, where it is written, and what came of it.
  private struct Held {
    let wanted: Wanted
    let offer: FileOffer
    let into: Into
    let partial: PartialArrival
  }

  private struct State {
    // The session fetching now, counted up, and whether it still is.
    var session = 0
    var serving = false
    // When this Mac last let go, on `elapsed`, the clipboard's change count then, and whether an offer was taken since.
    var letGo: Duration?
    var since = 0
    var taken = false
    var asking: FilesOffered?
    var waiting: Wanted?
    // A drag a place took, waiting its turn: fetched before any copy waiting, in a slot of its own so neither takes
    // the other's place.
    var dragging: Wanted?
    var current: Wanted?
    var held: Held?
    var cancel: (@Sendable () -> Void)?
    var cancelled = false
    // The share of the fetch under way last reported, in whole percent.
    var shown: UInt64 = 0
    // Wakes the session's loop when an offer is to be fetched.
    var wake: AsyncStream<Void>.Continuation?
    // Those waiting for nothing to be under way or waiting, by a number each.
    var settling: [Int: AsyncStream<Void>.Continuation] = [:]
    var waiters = 0
  }

  // Progress is reported each whole percent, not each piece.
  private static let percent: UInt64 = 100
  // How long the other Mac is given to answer a fetch, as it gives a new stream to say what it is: it answers at once,
  // or after looking at the offer again.
  private static let answerWithin = Duration.seconds(5)
  // How long the other Mac is given to end its side once the person cancelled: what it may still send is at most the
  // credit window, 256 KiB, which the slowest pace, 64 KB/s, sends in 4 s.
  private static let lingering = Duration.seconds(10)

  private let bringing: Bringing
  private let report: @Sendable (FetchReport?) -> Void
  private let pause: @Sendable (Duration) async throws -> Void
  private let elapsed: @Sendable () -> Duration
  private let state = Mutex(State())

  /// Creates the visit's fetches, none yet.
  ///
  /// - Parameters:
  ///   - bringing: Where fetched files arrive and go.
  ///   - pause: Waits for the other Mac's answer and for it to end its side after a cancel; the clock's sleep outside
  ///     tests.
  ///   - elapsed: Time on a clock that only goes forward, which tells how long ago this Mac let go.
  ///   - report: Told every change of the offer or fetch shown, nil once there is none, on no particular thread.
  public init(
    bringing: Bringing,
    pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    elapsed: @escaping @Sendable () -> Duration = Fetches.sinceStart(),
    report: @escaping @Sendable (FetchReport?) -> Void
  ) {
    self.bringing = bringing
    self.pause = pause
    self.elapsed = elapsed
    self.report = report
  }

  /// Time since now, on the continuous clock.
  ///
  /// - Returns: A function that reads it.
  public static func sinceStart() -> @Sendable () -> Duration {
    let start = ContinuousClock.now
    return { start.duration(to: .now) }
  }

  /// A session starts: from now only what it offers may be fetched, and nothing of the session before stands.
  ///
  /// - Returns: The session's turn, which its offers come with.
  public nonisolated func begin() -> Session {
    let (session, dropped) = state.withLock { state in
      state.session += 1
      state.serving = true
      let dropped = Self.forget(&state)
      return (Session(number: state.session), dropped)
    }
    Self.failDelivery(of: dropped)
    return session
  }

  /// This Mac let go of the other: an offer may follow.
  ///
  /// - Parameter since: This Mac's clipboard's change count now, which tells a copy made here after.
  public nonisolated func letGo(since: Int) {
    state.withLock { state in
      state.letGo = elapsed()
      state.since = since
      state.taken = false
    }
  }

  /// The other Mac offered what was copied there: fetched now, shown with Bring, or left, as ``BringRule`` says. One
  /// from a session that ended is left, and so is one to ask about while a fetch is under way, so its card never takes
  /// the place of the fetch's.
  ///
  /// - Parameters:
  ///   - offered: The offer.
  ///   - session: The session that offered it.
  ///   - writes: Whether this Mac's clipboard may take what comes: the person took control in this visit.
  public nonisolated func offer(_ offered: FilesOffered, from session: Session, writes: Bool) {
    let now = elapsed()
    let (choice, wake) = state.withLock { state -> (BringRule.Choice, AsyncStream<Void>.Continuation?) in
      guard state.serving, state.session == session.number else {
        return (.leave, nil)
      }
      let sinceLetGo = state.letGo.map { now - $0 }
      var choice = BringRule.choice(for: offered, writes: writes, sinceLetGo: sinceLetGo, taken: state.taken)
      if choice == .ask, state.current != nil {
        choice = .leave
      }
      guard choice != .leave else {
        return (choice, nil)
      }
      state.taken = true
      state.asking = choice == .ask ? offered : nil
      if choice == .bring {
        state.waiting = Wanted(taken: .copied(offered), since: state.since, asked: false)
      }
      return (choice, state.wake)
    }
    switch choice {
    case .bring:
      wake?.yield()
    case .ask:
      report(FetchReport(offered, stage: .asking))
    case .tooBig:
      report(FetchReport(offered, stage: .tooBig))
    case .leave:
      break
    }
  }

  /// The person pressed Bring: the offer waiting for it is fetched.
  ///
  /// - Parameter since: This Mac's clipboard's change count now.
  public nonisolated func bring(since: Int) {
    let wake = state.withLock { state -> AsyncStream<Void>.Continuation? in
      guard let asking = state.asking else {
        return nil
      }
      state.asking = nil
      state.waiting = Wanted(taken: .copied(asking), since: since, asked: true)
      return state.wake
    }
    wake?.yield()
  }

  /// A place on this Mac took the drop of what a drag out of the picture carries: it is fetched next, on the link of
  /// the session that offered it, and handed to `delivery` once whole. One from a session that ended fails at once.
  ///
  /// - Parameters:
  ///   - drag: The drag.
  ///   - session: The session that offered it.
  ///   - delivery: Where what comes goes.
  public nonisolated func fetch(drag: DragOffered, from session: Session, delivery: DragDelivery) {
    let (taken, replaced, wake) = state.withLock { state -> (Bool, Wanted?, AsyncStream<Void>.Continuation?) in
      guard state.serving, state.session == session.number else {
        return (false, nil, nil)
      }
      defer { state.dragging = Wanted(taken: .dragged(drag, delivery), since: state.since, asked: true) }
      return (true, state.dragging, state.wake)
    }
    guard taken else {
      delivery.failed()
      return
    }
    Self.failDelivery(of: replaced)
    wake?.yield()
  }

  /// The person pressed the card's ✕: a fetch under way is cancelled, the other Mac told and nothing kept; one waiting
  /// for the connection ends, and what came of it is thrown away; else an offer waiting for Bring is put away.
  public nonisolated func cancel() {
    let waited = state.withLock { state -> Held? in
      guard state.current == nil else {
        return nil
      }
      defer { state.held = nil }
      return state.held
    }
    if let waited {
      waited.partial.store.discard()
      report(waited.wanted.report(.ended(.failed(.cancelled))))
      return
    }
    let (dismissed, cancel) = state.withLock { state -> (Bool, (@Sendable () -> Void)?) in
      if state.current != nil {
        guard !state.cancelled else {
          return (false, nil)
        }
        state.cancelled = true
        return (false, state.cancel)
      }
      guard state.asking != nil else {
        return (false, nil)
      }
      state.asking = nil
      return (true, nil)
    }
    if dismissed {
      report(nil)
    }
    cancel?()
  }

  /// The visit is being left: what the person asked for is cancelled, and an offer waiting for Bring dropped; what
  /// came by itself goes on, as it was copied to be pasted once the window is gone.
  public nonisolated func leave() {
    let (dropped, cancel) = state.withLock { state -> (Wanted?, (@Sendable () -> Void)?) in
      state.asking = nil
      if state.waiting?.asked == true {
        state.waiting = nil
      }
      defer { state.dragging = nil }
      guard state.current?.asked == true, !state.cancelled else {
        return (state.dragging, nil)
      }
      state.cancelled = true
      return (state.dragging, state.cancel)
    }
    Self.failDelivery(of: dropped)
    cancel?()
  }

  /// The visit is over: a fetch waiting for the connection ends, and what came of it is thrown away.
  public nonisolated func close() {
    let held = state.withLock { state in
      defer { state.held = nil }
      return state.held
    }
    if let held {
      held.partial.store.discard()
      report(held.wanted.report(.ended(.dropped)))
    }
  }

  /// Returns once no fetch is under way or waiting, or the caller is cancelled; one kept for the connection counts only
  /// while a session serves, which may take it up, as one kept with none serving can't move.
  public nonisolated func settled() async {
    let (settles, settle) = AsyncStream<Void>.makeStream()
    let waiter = state.withLock { state -> Int? in
      let waiting = state.waiting != nil || state.dragging != nil
      guard state.current != nil || waiting || state.held != nil && state.serving else {
        return nil
      }
      state.waiters += 1
      state.settling[state.waiters] = settle
      return state.waiters
    }
    guard let waiter else {
      return
    }
    settle.onTermination = { [weak self] _ in
      self?.state.withLock { _ = $0.settling.removeValue(forKey: waiter) }
    }
    for await _ in settles {}
  }

  /// Fetches what one session offers on its link, until it is cancelled, first taking up a fetch a link cut; then an
  /// offer waiting fails, as its number ends with the session.
  ///
  /// - Parameters:
  ///   - link: The session's link.
  ///   - session: The session's turn, from ``begin()``.
  func serve(_ link: Link, as session: Session) async {
    let (wakes, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    state.withLock { $0.wake = wake }
    var waking = wakes.makeAsyncIterator()
    // A link that ended fetches nothing more: what was kept waits for the next session.
    while !Task.isCancelled, !link.hasEnded {
      if let held = takeHeld() {
        await resume(held, on: link)
        continue
      }
      guard let wanted = next() else {
        _ = await waking.next(isolation: #isolation)
        continue
      }
      await fetch(wanted, on: link)
    }
    let left = state.withLock { state -> (shown: FetchReport?, dropped: Wanted?)? in
      guard state.session == session.number else {
        return nil
      }
      defer {
        state.serving = false
        state.wake = nil
      }
      let left = state.dragging ?? state.waiting
      let shown = state.asking.map { FetchReport($0, stage: .ended(.dropped)) } ?? left?.report(.ended(.dropped))
      return (shown, Self.forget(&state))
    }
    if let left {
      Self.failDelivery(of: left.dropped)
      if let shown = left.shown {
        report(shown)
      }
    }
    settle()
  }

  // Nothing offered stands, and no let go counts: a session's offers end with it. The drag that was waiting, whose
  // promises then fail.
  private static func forget(_ state: inout State) -> Wanted? {
    defer {
      state.asking = nil
      state.waiting = nil
      state.dragging = nil
      state.letGo = nil
      state.taken = false
    }
    return state.dragging
  }

  // The fetch a link cut, now under way again: a cancel from here reaches it as one under way.
  private func takeHeld() -> Held? {
    state.withLock { state in
      guard let held = state.held else {
        return nil
      }
      state.held = nil
      Self.underWay(held.wanted, &state)
      return held
    }
  }

  // A fetch's run begins: nothing cancelled yet.
  private static func underWay(_ wanted: Wanted, _ state: inout State) {
    state.current = wanted
    state.cancel = nil
    state.cancelled = false
  }

  private func next() -> Wanted? {
    state.withLock { state in
      guard let wanted = state.dragging ?? state.waiting else {
        return nil
      }
      if state.dragging != nil {
        state.dragging = nil
      } else {
        state.waiting = nil
      }
      Self.underWay(wanted, &state)
      return wanted
    }
  }

  private func fetch(_ wanted: Wanted, on link: Link) async {
    begin(wanted, from: 0)
    let ended = await transfer(wanted, on: link)
    finish(wanted, ended, resumed: false, linkEnded: link.hasEnded)
  }

  // Takes up a fetch the link cut, on a stream that resumes it: what is still to come must fit in the room here.
  private func resume(_ held: Held, on link: Link) async {
    begin(held.wanted, from: held.partial.written)
    let ended = await transfer(held, on: link)
    finish(held.wanted, ended, resumed: true, linkEnded: link.hasEnded)
  }

  // A fetch's card from what came of it so far. A drag's bytes are counted only as its transfer begins, so its share
  // starts from nothing, where a copy of no bytes has nothing more to show.
  private func begin(_ wanted: Wanted, from taken: UInt64) {
    let bytes = wanted.bytes
    let unknown: UInt64
    if case .dragged = wanted.taken {
      unknown = 0
    } else {
      unknown = Self.percent
    }
    state.withLock { state in
      state.shown = bytes == 0 ? unknown : taken * Self.percent / bytes
    }
    report(wanted.report(.getting(taken: taken, of: bytes)))
  }

  // A drag's promises fail with its fetch, unless what came was put where they asked.
  private static func failDelivery(of wanted: Wanted?) {
    if case .dragged(_, let delivery)? = wanted?.taken {
      delivery.failed()
    }
  }

  // A fetch's run ended. Cut, it is kept as ``CutRule`` says, its card saying it waits for the connection; else it is
  // over, so.
  private func finish(_ wanted: Wanted, _ ended: FetchReport.Stage, resumed: Bool, linkEnded: Bool) {
    Log.files.notice("A fetch ended: \(String(describing: ended), privacy: .public)")
    let dropped = state.withLock { state -> PartialArrival? in
      state.current = nil
      state.cancel = nil
      guard case .paused = ended, let held = state.held else {
        return nil
      }
      let next = CutRule.next(
        after: .cut,
        resumable: true,
        resuming: resumed,
        sessionEnding: Task.isCancelled || linkEnded
      )
      switch next {
      case .keep, .resumeNow:
        return nil
      case .end, .sendAgain:
        state.held = nil
        return held.partial
      }
    }
    dropped?.store.discard()
    if !ended.isPlaced {
      Self.failDelivery(of: wanted)
    }
    report(wanted.report(dropped == nil ? ended : .ended(.dropped)))
    settle()
  }

  // Opens a stream for the fetch and takes what comes on it, then lets the stream go.
  private func transfer(_ wanted: Wanted, on link: Link) async -> FetchReport.Stage {
    guard !isCancelled, let fetch = FileFetch(id: wanted.id) else {
      return .ended(.failed(.cancelled))
    }
    let stream: SideStream<FileMessage>
    do {
      stream = try await link.openFileStream()
    } catch .notOpened {
      return .ended(.notOpened)
    } catch {
      return .ended(.dropped)
    }
    let ended = await take(wanted, fetch, on: stream)
    await stream.end()
    return ended
  }

  // Opens a stream that resumes a cut fetch, once what is still to come fits here, and takes the rest of it, then
  // lets the stream go. One the shared Mac no longer holds ends as the link that cut it.
  private func transfer(_ held: Held, on link: Link) async -> FetchReport.Stage {
    let still = held.offer.bytes - min(held.partial.written, held.offer.bytes)
    let room = bringing.folder.room()
    if case .folder = held.into, !(room.map { Room.fits(still, in: $0) } ?? false) {
      held.partial.store.discard()
      return .ended(.failed(.noRoom))
    }
    guard let stream = try? await link.openFileStream() else {
      return keep(held)
    }
    let ended = await take(held, on: stream)
    await stream.end()
    return ended == .ended(.refused(.gone)) ? .ended(.dropped) : ended
  }

  private func take(_ held: Held, on stream: SideStream<FileMessage>) async -> FetchReport.Stage {
    do {
      try await stream.send(.resume(FileResume(offer: held.offer)))
    } catch {
      return keep(held)
    }
    let pause = pause
    let arrival = await FileReceiving.resume(
      held.partial,
      on: stream,
      cancelling: { [weak self] cancel in self?.cancelling(cancel) },
      lingering: { try? await pause(Self.lingering) },
      progress: { [weak self] taken in self?.took(taken, of: held.wanted) }
    )
    return await arrived(arrival, held.wanted, held.offer, held.into, on: stream)
  }

  // Keeps a cut fetch, as it stood, to be taken up again; one the person cancelled meanwhile ends.
  private func keep(_ held: Held) -> FetchReport.Stage {
    let cancelled = state.withLock { state in
      if !state.cancelled {
        state.held = held
      }
      return state.cancelled
    }
    guard !cancelled else {
      held.partial.store.discard()
      return .ended(.failed(.cancelled))
    }
    return .paused(taken: held.partial.written, of: held.wanted.bytes)
  }

  private func take(_ wanted: Wanted, _ fetch: FileFetch, on stream: SideStream<FileMessage>) async -> FetchReport.Stage
  {
    do {
      try await stream.send(.fetch(fetch))
    } catch {
      return .ended(.dropped)
    }
    switch await answer(on: stream) {
    case .message(.offer(let offer)):
      return await receive(offer, wanted, on: stream)
    case .message(.refuse(let refusal)):
      return .ended(.refused(refusal))
    case .message(.failed(let failure)):
      return .ended(.failed(failure))
    case .message(nil), .dropped:
      return .ended(.dropped)
    case .message:
      try? await stream.send(.failed(.badEntry))
      return .ended(.failed(.badEntry))
    case .cancelled:
      return .ended(.failed(.cancelled))
    case .late:
      return .ended(.notOpened)
    }
  }

  // The first answer, raced against the person's cancel and the time it is given. On a cancel the other Mac is told,
  // and its read is left to come back, as the other Mac ends its side once told, for as long as it is given, as
  // `FileReceiving` does. A read cut short ends a stream this Mac opened and is giving up, which its hold keeps rather
  // than let go unconnected.
  private func answer(on stream: SideStream<FileMessage>) async -> Answer {
    let (cancels, cancel) = AsyncStream<Void>.makeStream()
    cancelling { cancel.yield() }
    let pause = pause
    let answer = await withTaskGroup(of: Answer.self) { group in
      group.addTask {
        do {
          return .message(try await stream.next())
        } catch {
          return .dropped
        }
      }
      group.addTask {
        for await _ in cancels {
          return .cancelled
        }
        return .dropped
      }
      group.addTask {
        try? await pause(Self.answerWithin)
        return .late
      }
      let first = await group.next() ?? .dropped
      cancel.finish()
      if case .cancelled = first {
        try? await stream.send(.failed(.cancelled))
        try? await stream.finish()
        group.addTask {
          try? await pause(Self.lingering)
          return .late
        }
        // Whichever ends first of the read and the time given; what is left of the race is over.
        while let next = await group.next() {
          if case .cancelled = next {
            continue
          }
          break
        }
      }
      group.cancelAll()
      return first
    }
    state.withLock { $0.cancel = nil }
    return answer
  }

  // The other Mac's offer, checked against what it offered; then what comes, kept and put in place.
  private func receive(
    _ offer: FileOffer,
    _ wanted: Wanted,
    on stream: SideStream<FileMessage>
  ) async -> FetchReport.Stage {
    let picture = offer.purpose == .pastedPicture
    let room = picture ? nil : bringing.folder.room()
    let answer =
      switch wanted.taken {
      case .copied(let offered): TakeGate.answer(to: offer, offered: offered, room: room)
      case .dragged(let drag, _): TakeGate.answer(to: offer, dragged: drag, room: room)
      }
    let wanted = wanted.begun(with: offer)
    switch answer {
    case .take:
      break
    case .refuse(let refusal):
      try? await stream.send(.refuse(refusal))
      return .ended(.refused(refusal))
    case .fail(let failure):
      try? await stream.send(.failed(failure))
      return .ended(.failed(failure))
    }
    guard !isCancelled else {
      try? await stream.send(.failed(.cancelled))
      return .ended(.failed(.cancelled))
    }
    let into: Into
    if picture {
      into = .memory(HeldPicture(expecting: offer.bytes))
    } else if let arrival = bringing.folder.arrival() {
      into = .folder(arrival.store, arrival.folder)
    } else {
      try? await stream.send(.refuse(.cantUseFolder))
      return .ended(.refused(.cantUseFolder))
    }
    do {
      try await stream.send(.accept)
    } catch {
      into.store.discard()
      return .ended(.dropped)
    }
    let pause = pause
    let arrival = await FileReceiving.receive(
      offer,
      on: stream,
      into: into.store,
      cancelling: { [weak self] cancel in self?.cancelling(cancel) },
      lingering: { try? await pause(Self.lingering) },
      progress: { [weak self] taken in self?.took(taken, of: wanted) }
    )
    return await arrived(arrival, wanted, offer, into, on: stream)
  }

  // What came: whole, kept and put in place; cut, kept with what came of it, to be taken up.
  private func arrived(
    _ arrival: FileArrival,
    _ wanted: Wanted,
    _ offer: FileOffer,
    _ into: Into,
    on stream: SideStream<FileMessage>
  ) async -> FetchReport.Stage {
    switch (arrival, into) {
    case (.arrived(let roots), .memory(let held)):
      return await land(picture: held.bytes, named: roots.first ?? offer.name, since: wanted.since, on: stream)
    case (.arrived(let roots), .folder(_, let folder)):
      let files = roots.map { folder.appending(path: $0) }
      if case .dragged(let drag, let delivery) = wanted.taken {
        return await place(files, roots: roots, of: drag, by: delivery, on: stream)
      }
      return await land(files: files, named: roots.first ?? offer.name, since: wanted.since, on: stream)
    case (.failed(let failure), _):
      return .ended(.failed(failure))
    case (.refused(let refusal), _):
      return .ended(.refused(refusal))
    case (.cut(let partial), _):
      guard case .copied = wanted.taken else {
        partial.store.discard()
        return .ended(.dropped)
      }
      return keep(Held(wanted: wanted, offer: offer, into: into, partial: partial))
    }
  }

  // Files whole: kept out of the visit's folder, then on the clipboard, or shown in Finder when something was copied
  // here since, and the other Mac told which.
  private func land(
    files: [URL],
    named first: String,
    since: Int,
    on stream: SideStream<FileMessage>
  ) async -> FetchReport.Stage {
    let kept = bringing.folder.keep(files)
    let onClipboard = await bringing.copy(.files(kept), since)
    if !onClipboard {
      await bringing.folder.reveal(kept)
    }
    let landing = FileLanding(outcome: onClipboard ? .onClipboard : .shown, name: first)
    try? await stream.send(.landed(landing))
    return .ended(.landed(landing))
  }

  // A drag's items whole: each moved to the place the drop gave its promise, and the other Mac told it was saved, or
  // that it wasn't when any item asked for couldn't go there. What came must be the items offered, by name and in
  // order, or nothing of it is placed.
  private func place(
    _ files: [URL],
    roots: [String],
    of drag: DragOffered,
    by delivery: DragDelivery,
    on stream: SideStream<FileMessage>
  ) async -> FetchReport.Stage {
    guard roots == drag.items.map(\.name) else {
      try? await stream.send(.failed(.badEntry))
      return .ended(.failed(.badEntry))
    }
    guard let placement = await delivery.deliver(files) else {
      try? await stream.send(.failed(.couldntWrite))
      return .ended(.failed(.couldntWrite))
    }
    let told: FileMessage =
      placement.isWhole ? .landed(FileLanding(outcome: .saved, name: placement.first)) : .failed(.couldntWrite)
    try? await stream.send(told)
    return .placed(placement)
  }

  // A picture whole: on the clipboard as the PNG it must be, unless something was copied here since, when it has
  // nowhere else to go; never kept.
  private func land(
    picture: Data,
    named first: String,
    since: Int,
    on stream: SideStream<FileMessage>
  ) async -> FetchReport.Stage {
    guard HeldPicture.isPNG(picture) else {
      try? await stream.send(.failed(.badEntry))
      return .ended(.failed(.badEntry))
    }
    guard await bringing.copy(.picture(picture), since) else {
      try? await stream.send(.failed(.cancelled))
      return .leftOffClipboard
    }
    let landing = FileLanding(outcome: .onClipboard, name: first)
    try? await stream.send(.landed(landing))
    return .ended(.landed(landing))
  }

  private nonisolated var isCancelled: Bool {
    state.withLock { $0.cancelled }
  }

  // A cancel that came before the receiver could be told is passed on at once.
  private nonisolated func cancelling(_ cancel: @escaping @Sendable () -> Void) {
    let already = state.withLock { state in
      state.cancel = cancel
      return state.cancelled
    }
    if already {
      cancel()
    }
  }

  private nonisolated func took(_ taken: UInt64, of wanted: Wanted) {
    let bytes = wanted.bytes
    let whole = bytes == 0 ? Self.percent : taken * Self.percent / bytes
    // Never back: a fetch taken up whose file comes again from its start stays where it was until it passes it.
    let moved = state.withLock { state in
      guard whole > state.shown else {
        return false
      }
      state.shown = whole
      return true
    }
    if moved {
      report(wanted.report(.getting(taken: taken, of: bytes)))
    }
  }

  // Those waiting for the fetches to settle go on, once nothing is under way or waiting.
  private nonisolated func settle() {
    let settled = state.withLock { state -> [AsyncStream<Void>.Continuation] in
      let waiting = state.waiting != nil || state.dragging != nil
      guard state.current == nil, !waiting, state.held == nil || !state.serving else {
        return []
      }
      defer { state.settling = [:] }
      return Array(state.settling.values)
    }
    for waiting in settled {
      waiting.finish()
    }
  }
}
