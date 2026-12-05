import EchoLink
import EchoWire
import Foundation
import Synchronization

/// The files and pictures the other Mac offers in one visit, fetched one at a time on the link of the session that
/// offered them: what ``BringRule`` brings comes by itself, what it asks about waits for Bring, and a newer offer takes
/// the place of one waiting. What comes is checked by ``TakeGate`` and ``FileIntake``, kept, and put on this Mac's
/// clipboard, or shown in Finder when something was copied here since. A fetch under way when the link drops fails, and
/// so does an offer waiting, as its number ends with its session: nothing is tried again.
/// The files and pictures the other Mac offers in one visit, fetched one at a time on the link of the session that
/// offered them: what ``BringRule`` brings comes by itself, what it asks about waits for Bring, and a newer offer takes
/// the place of one waiting. What comes is checked by ``TakeGate`` and ``FileIntake``, kept, and put on this Mac's
/// clipboard, or shown in Finder when something was copied here since. Offer numbers are counted in a session: one from
/// a session that ended is never fetched, and a fetch under way when the link drops fails, as does an offer waiting.
/// Nothing is tried again.
public actor Fetches {
  /// One session's turn at fetching: what it offers is fetched only on its own link.
  public struct Session: Equatable, Sendable {
    fileprivate let number: Int
  }

  private struct Wanted {
    let offered: FilesOffered
    // The clipboard's change count as this Mac let go, or as Bring was pressed, which tells a copy made here since.
    let since: Int
    // Whether the person asked for it with Bring, rather than it coming by itself.
    let asked: Bool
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
    var current: Wanted?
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
    state.withLock { state in
      state.session += 1
      state.serving = true
      Self.forget(&state)
      return Session(number: state.session)
    }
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
        state.waiting = Wanted(offered: offered, since: state.since, asked: false)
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
      state.waiting = Wanted(offered: asking, since: since, asked: true)
      return state.wake
    }
    wake?.yield()
  }

  /// The person pressed the card's ✕: a fetch under way is cancelled, the other Mac told and nothing kept; else an
  /// offer waiting for Bring is put away.
  public nonisolated func cancel() {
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
    let cancel = state.withLock { state -> (@Sendable () -> Void)? in
      state.asking = nil
      if state.waiting?.asked == true {
        state.waiting = nil
      }
      guard state.current?.asked == true, !state.cancelled else {
        return nil
      }
      state.cancelled = true
      return state.cancel
    }
    cancel?()
  }

  /// Returns once no fetch is under way or waiting, or the caller is cancelled.
  public nonisolated func settled() async {
    let (settles, settle) = AsyncStream<Void>.makeStream()
    let waiter = state.withLock { state -> Int? in
      guard state.current != nil || state.waiting != nil else {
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

  /// Fetches what one session offers on its link, until it is cancelled; then a fetch under way, and an offer
  /// waiting, fail, as their numbers end with the session.
  ///
  /// - Parameters:
  ///   - link: The session's link.
  ///   - session: The session's turn, from ``begin()``.
  func serve(_ link: Link, as session: Session) async {
    let (wakes, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    state.withLock { $0.wake = wake }
    var waking = wakes.makeAsyncIterator()
    while !Task.isCancelled {
      guard let wanted = next() else {
        _ = await waking.next(isolation: #isolation)
        continue
      }
      await fetch(wanted, on: link)
    }
    let left = state.withLock { state -> FilesOffered? in
      guard state.session == session.number else {
        return nil
      }
      defer {
        state.serving = false
        state.wake = nil
        Self.forget(&state)
      }
      return state.asking ?? state.waiting?.offered
    }
    if let left {
      report(FetchReport(left, stage: .ended(.dropped)))
    }
    settle()
  }

  // Nothing offered stands, and no let go counts: a session's offers end with it.
  private static func forget(_ state: inout State) {
    state.asking = nil
    state.waiting = nil
    state.letGo = nil
    state.taken = false
  }

  private func next() -> Wanted? {
    state.withLock { state in
      defer { state.waiting = nil }
      return state.waiting
    }
  }

  private func fetch(_ wanted: Wanted, on link: Link) async {
    state.withLock { state in
      state.current = wanted
      state.cancel = nil
      state.cancelled = false
      state.shown = 0
    }
    report(FetchReport(wanted.offered, stage: .getting(taken: 0, of: wanted.offered.bytes)))
    let ended = await transfer(wanted, on: link)
    Log.files.notice("A fetch ended: \(String(describing: ended), privacy: .public)")
    state.withLock { state in
      state.current = nil
      state.cancel = nil
    }
    report(FetchReport(wanted.offered, stage: Task.isCancelled ? .ended(.dropped) : ended))
    settle()
  }

  // Opens a stream for the fetch and takes what comes on it, then lets the stream go.
  private func transfer(_ wanted: Wanted, on link: Link) async -> FetchReport.Stage {
    guard !isCancelled, let fetch = FileFetch(id: wanted.offered.id) else {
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
    switch TakeGate.answer(to: offer, offered: wanted.offered, room: picture ? nil : bringing.folder.room()) {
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
      progress: { [weak self] taken in self?.took(taken, of: wanted.offered) }
    )
    switch (arrival, into) {
    case (.arrived(let roots), .memory(let held)):
      return await land(picture: held.bytes, named: roots.first ?? offer.name, since: wanted.since, on: stream)
    case (.arrived(let roots), .folder(_, let folder)):
      let files = roots.map { folder.appending(path: $0) }
      return await land(files: files, named: roots.first ?? offer.name, since: wanted.since, on: stream)
    case (.failed(let failure), _):
      return .ended(.failed(failure))
    case (.dropped, _):
      return .ended(.dropped)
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

  private nonisolated func took(_ taken: UInt64, of offered: FilesOffered) {
    let whole = offered.bytes == 0 ? Self.percent : taken * Self.percent / offered.bytes
    let moved = state.withLock { state in
      defer { state.shown = whole }
      return whole != state.shown
    }
    if moved {
      report(FetchReport(offered, stage: .getting(taken: taken, of: offered.bytes)))
    }
  }

  // Those waiting for the fetches to settle go on, once nothing is under way or waiting.
  private nonisolated func settle() {
    let settled = state.withLock { state -> [AsyncStream<Void>.Continuation] in
      guard state.current == nil, state.waiting == nil else {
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
