import EchoLink
import EchoWire
import Foundation
import Synchronization

/// The files the person drops on the picture, or pastes, in one visit, sent one transfer at a time, a later one waiting
/// its turn, at the side pace the visit's clock probes set. A drop the link cuts waits, with those behind it, and goes
/// on from where it stopped on the visit's next session, as ``CutRule`` says; a paste cut, waiting as a session ends,
/// or made while none serves fails. What still waits when the visit is over fails then.
public actor Transfers {
  // One drop or paste to send, and where it stands: from the start, or taken up after the link cut it.
  private struct Job {
    let drop: FileDrop
    // The walk, the offer it went as and where it is read, once the other Mac took it and the link cut it.
    var cut: (walk: FileWalk, offer: FileOffer, source: FileSource)?
    // Where it had got to on the card, carried across sessions.
    var shown: TransferReport?
  }

  private struct Queue {
    // A drop the link cut, which goes before those waiting once a session serves again.
    var paused: Job?
    var waiting: [Job] = []
    var current: TransferReport?
    // Wakes the session's loop when a drop comes.
    var wake: AsyncStream<Void>.Continuation?
    var cancel: (@Sendable () -> Void)?
    var cancelled = false
    // The bytes of files the transfer under way handed to the link so far, and when its sending was over, if the
    // other Mac was then given time to end its side.
    var handed: UInt64 = 0
    var over: ContinuousClock.Instant?
    // Each paste's hold until its transfer ends, by the paste's number, the last one given, and the one under way.
    var holds: [Int: Holding] = [:]
    var pastes = 0
    var holding: Int?
    // Whether a session serves now.
    var serving = false
    // The visit is over: nothing waits from now.
    var closed = false
    // The offer of a drop cancelled while it waited for the connection, whose other half is told on the next session.
    var cancelledOffer: FileOffer?
  }

  // A paste's hold, and where the paste waiting on it hears how it ended.
  private struct Holding {
    var hold = PasteHold()
    let told: AsyncStream<PasteHold.Step>.Continuation
  }

  // Progress is reported each whole percent, not each piece.
  private static let percent: UInt64 = 100
  // How long the other Mac is given to end its side once a transfer is over: what it may still have to read is at
  // most the credit window, 256 KiB, which the slowest pace, 64 KB/s, sends in 4 s.
  private static let lingering = Duration.seconds(10)
  // How long a link whose stream failed is given to show it ended: Network marks the connection failed as it fails
  // its streams, within milliseconds, so this only bounds the wait when the other Mac ended the stream alone.
  private static let linkEnding = Duration.milliseconds(500)

  private let source: FileSource
  private let report: @Sendable (TransferReport) -> Void
  private let pause: @Sendable (Duration) async throws -> Void
  private let pacing = SidePacing()
  private let queue = Mutex(Queue())

  /// Creates the visit's transfers, none yet.
  ///
  /// - Parameters:
  ///   - source: Where dropped files are read.
  ///   - pause: Waits between pieces at the pace; the clock's sleep outside tests.
  ///   - report: Told every change of the transfer under way, on no particular thread.
  public init(
    source: FileSource = .disk,
    pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    report: @escaping @Sendable (TransferReport) -> Void
  ) {
    self.source = source
    self.pause = pause
    self.report = report
  }

  /// Sends dropped files once those before them have gone.
  ///
  /// - Parameter drop: The drop.
  public nonisolated func add(_ drop: FileDrop) {
    let (taken, wake, current) = queue.withLock { queue in
      // A paste made while no session serves would land late, over whatever was copied there since.
      guard !queue.closed, queue.serving || drop.purpose == .dropped else {
        return (false, queue.wake, queue.current)
      }
      queue.waiting.append(Job(drop: drop))
      queue.current?.waiting = queue.waiting.count
      return (true, queue.wake, queue.current)
    }
    guard taken else {
      end(Job(drop: drop), .dropped)
      return
    }
    if let current {
      report(current)
    }
    wake?.yield()
  }

  /// Sends files copied here as a paste, once the transfers before it have gone, and waits for them to be on the other
  /// Mac's clipboard, for at most ``PasteHold/patience``.
  ///
  /// - Parameter files: The files and folders.
  /// - Returns: How the hold ended, which says whether the ⌘V follows.
  public nonisolated func paste(_ files: [URL]) async -> PasteHold.Step {
    await paste(FileDrop(files: files, x: 0, y: 0, purpose: .pastedFiles))
  }

  /// Sends a picture copied here as a paste, read from memory, as ``paste(_:)`` sends files.
  ///
  /// - Parameters:
  ///   - picture: The picture's PNG bytes.
  ///   - name: The name it goes by while it goes.
  /// - Returns: How the hold ended, which says whether the ⌘V follows.
  public nonisolated func paste(picture: Data, named name: String) async -> PasteHold.Step {
    let url = URL(filePath: "/")
      .appending(path: name, directoryHint: .notDirectory)
    return await paste(FileDrop(files: [url], x: 0, y: 0, purpose: .pastedPicture, source: .bytes(picture, at: url)))
  }

  /// Cancels the transfer under way, if cancelling still changes anything, or the one waiting for the connection, whose
  /// other half the other Mac is told to throw away once it is back; those waiting behind it go on.
  public nonisolated func cancel() {
    let (cancel, waited) = queue.withLock { queue -> ((@Sendable () -> Void)?, Job?) in
      if let job = queue.paused, job.shown?.isCancellable == true {
        queue.paused = nil
        queue.cancelledOffer = job.cut?.offer
        return (nil, job)
      }
      guard queue.current?.isCancellable == true, !queue.cancelled else {
        return (nil, nil)
      }
      queue.cancelled = true
      return (queue.cancel, nil)
    }
    cancel?()
    if let waited {
      end(waited, .failed(.cancelled))
    }
  }

  /// The visit is over: whatever waits, for its turn or for the connection, fails, as the link went.
  public nonisolated func close() {
    let left = queue.withLock { queue in
      defer {
        queue.closed = true
        queue.paused = nil
        queue.waiting = []
        queue.cancelledOffer = nil
      }
      return (queue.paused.map { [$0] } ?? []) + queue.waiting
    }
    for job in left {
      end(job, .dropped)
    }
  }

  /// A clock probe came back, which sets the pace.
  ///
  /// - Parameters:
  ///   - roundTrip: Its round trip, without the time the other Mac held it.
  ///   - at: When it came back, in host time.
  public nonisolated func heard(_ roundTrip: Duration, at: UInt64) {
    pacing.heard(roundTrip, at: at)
  }

  /// Sends what is dropped on the link of one session, until it is cancelled or its link ends: first the word that a
  /// drop the last link cut was cancelled, if one was, which waits up to the other Mac's lingering; then a drop the
  /// last link cut, taken up where it stopped. Then pastes still waiting fail, as one landing late could overwrite a
  /// newer copy on the other Mac; drops wait for the next session.
  ///
  /// - Parameter link: The session's link.
  func serve(_ link: Link) async {
    let (wakes, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let cancelled = queue.withLock { queue in
      queue.serving = true
      queue.wake = wake
      defer { queue.cancelledOffer = nil }
      return queue.cancelledOffer
    }
    if let cancelled {
      await tell(cancelled, on: link)
    }
    var waking = wakes.makeAsyncIterator()
    // A link that ended sends nothing more: what was kept waits for the next session, in order.
    while !Task.isCancelled, !link.hasEnded {
      guard let job = next() else {
        _ = await waking.next(isolation: #isolation)
        continue
      }
      await run(job, on: link)
    }
    let pastes = queue.withLock { queue in
      defer {
        queue.waiting.removeAll { $0.drop.purpose != .dropped }
        queue.serving = false
        queue.wake = nil
      }
      return queue.waiting.filter { $0.drop.purpose != .dropped }
    }
    for job in pastes {
      end(job, .dropped)
    }
    // A drop waiting for the connection shows again, as a paste's end took the card.
    let paused = queue.withLock { queue -> TransferReport? in
      guard !pastes.isEmpty, var shown = queue.paused?.shown else {
        return nil
      }
      shown.waiting = queue.waiting.count
      queue.current = shown
      return shown
    }
    if let paused {
      report(paused)
    }
  }

  private nonisolated func paste(_ drop: FileDrop) async -> PasteHold.Step {
    let (told, tell) = AsyncStream<PasteHold.Step>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let number = queue.withLock { queue in
      queue.pastes += 1
      queue.holds[queue.pastes] = Holding(told: tell)
      return queue.pastes
    }
    var drop = drop
    drop.hold = number
    add(drop)
    // Whichever comes first: the transfer's end, or the patience running out.
    return await withTaskGroup(of: PasteHold.Step?.self) { group in
      group.addTask { [pause] in
        try? await pause(PasteHold.patience)
        return self.ranOut(number)
      }
      group.addTask {
        for await step in told {
          return step
        }
        return nil
      }
      var step = PasteHold.Step.missed
      for await ended in group {
        if let ended {
          step = ended
          break
        }
      }
      group.cancelAll()
      return step
    }
  }

  // The paste's patience ran out before its transfer ended: the input it held goes on, and its chip shows from now.
  private nonisolated func ranOut(_ number: Int) -> PasteHold.Step? {
    let (step, shown) = queue.withLock { queue -> (PasteHold.Step?, TransferReport?) in
      guard let step = queue.holds[number]?.hold.ranOut() else {
        return (nil, nil)
      }
      guard queue.holding == number, var current = queue.current else {
        return (step, nil)
      }
      current.hold = queue.holds[number]?.hold
      queue.current = current
      return (step, current)
    }
    if let shown {
      report(shown)
    }
    return step
  }

  // A paste's transfer ended: so does its hold, unless the patience ran out first, and the paste waiting is told.
  private nonisolated func settle(_ drop: FileDrop, _ end: FileEnd) -> PasteHold? {
    guard let number = drop.hold else {
      return nil
    }
    return queue.withLock { queue in
      guard var holding = queue.holds.removeValue(forKey: number) else {
        return nil
      }
      if let step = holding.hold.ended(end) {
        holding.told.yield(step)
      }
      holding.told.finish()
      return holding.hold
    }
  }

  private func next() -> Job? {
    queue.withLock { queue in
      if let paused = queue.paused {
        queue.paused = nil
        return paused
      }
      return queue.waiting.isEmpty ? nil : queue.waiting.removeFirst()
    }
  }

  // Sends a job, from the start or taken up, and does what ``CutRule`` says once its stream ended: on this session at
  // once, or kept for the next.
  private func run(_ job: Job, on link: Link) async {
    var job = job
    var shown = job.shown ?? TransferReport(name: Self.name(of: job.drop), count: job.drop.files.count, stage: .reading)
    shown.purpose = job.drop.purpose
    start(&shown, holding: job.drop.hold)
    let resuming = job.cut != nil
    let end: FileEnd
    if let cut = job.cut {
      end = await resume(cut, &shown, on: link)
    } else {
      (end, job.cut) = await transfer(job.drop, &shown, on: link)
    }
    // The card as last shown, which the sender's progress moved on from the one it began with.
    if let latest = queue.withLock({ $0.current?.stage }) {
      shown.stage = latest
    }
    let linkEnded = await Self.ended(link, after: end, pause: pause)
    let ending = Task.isCancelled || linkEnded
    let next = CutRule.next(
      after: end,
      resumable: job.drop.purpose == .dropped,
      resuming: resuming,
      sessionEnding: ending
    )
    job.shown = shown
    switch next {
    case .end(let end):
      shown.hold = settle(job.drop, end)
      update(&shown, .ended(end))
      job.drop.finished()
    case .keep(let resumes):
      job.cut = resumes ? job.cut : nil
      keep(job, &shown)
    case .resumeNow:
      await run(job, on: link)
    case .sendAgain:
      job.cut = nil
      await run(job, on: link)
    }
  }

  // Keeps a job to go first once a session serves again, its card saying it waits for the connection where it stood;
  // once the visit is over, it ends instead.
  private func keep(_ job: Job, _ shown: inout TransferReport) {
    var job = job
    let (sent, total) =
      switch shown.stage {
      case .sending(let sent, let total), .paused(let sent, let total): (sent, total)
      case .reading, .ended: (0, shown.bytes)
      }
    shown.stage = .paused(sent: sent, of: total)
    job.shown = shown
    let kept = queue.withLock { [shown] queue in
      guard !queue.closed else {
        return false
      }
      var current = shown
      current.waiting = queue.waiting.count
      queue.paused = job
      queue.current = current
      return true
    }
    guard kept else {
      end(job, .dropped)
      return
    }
    report(shown)
  }

  // Ends a job that never runs again: its card, its paste's hold, and its copies.
  private nonisolated func end(_ job: Job, _ end: FileEnd) {
    var shown = job.shown ?? TransferReport(name: Self.name(of: job.drop), count: job.drop.files.count, stage: .reading)
    shown.purpose = job.drop.purpose
    shown.stage = .ended(end)
    shown.hold = settle(job.drop, end)
    shown.waiting = queue.withLock { queue in
      queue.current = nil
      return queue.waiting.count
    }
    report(shown)
    job.drop.finished()
  }

  private func transfer(
    _ drop: FileDrop,
    _ shown: inout TransferReport,
    on link: Link
  ) async -> (FileEnd, (walk: FileWalk, offer: FileOffer, source: FileSource)?) {
    let source = drop.source ?? source
    let walk = FileWalk(drop.files, source: source)
    shown.name = walk.roots.first ?? shown.name
    shown.linksLeftOut = walk.linksLeftOut
    shown.missed = drop.missed
    shown.bytes = walk.bytes
    if let unreadable = walk.unreadable {
      shown.name = unreadable
      return (.failed(.couldntRead), nil)
    }
    guard !walk.tooMany else {
      return (.refused(.tooManyItems), nil)
    }
    guard !isCancelled else {
      return (.failed(.cancelled), nil)
    }
    guard
      let offer = FileOffer(
        purpose: drop.purpose,
        x: drop.x,
        y: drop.y,
        items: UInt32(walk.items.count),
        bytes: walk.bytes,
        name: shown.name
      )
    else {
      return (.failed(.couldntRead), nil)
    }
    let end = await send(walk, &shown, on: link) { stream, pace, cancelling, lingering, progress, unreadable in
      await FileSending.send(
        walk,
        as: offer,
        on: stream,
        source: source,
        pace: pace,
        cancelling: cancelling,
        lingering: lingering,
        progress: progress,
        unreadable: unreadable
      )
    }
    return (end, (walk, offer, source))
  }

  // Takes up a drop the link cut, on a stream that resumes it.
  private func resume(
    _ cut: (walk: FileWalk, offer: FileOffer, source: FileSource),
    _ shown: inout TransferReport,
    on link: Link
  ) async -> FileEnd {
    let message = FileResume(offer: cut.offer)
    return await send(cut.walk, &shown, on: link) { stream, pace, cancelling, lingering, progress, unreadable in
      do {
        try await stream.send(.resume(message))
      } catch {
        return .dropped
      }
      return await FileSending.resume(
        cut.walk,
        as: message,
        on: stream,
        source: cut.source,
        pace: pace,
        cancelling: cancelling,
        lingering: lingering,
        progress: progress,
        unreadable: unreadable
      )
    }
  }

  // Opens a stream and sends on it, from the start or taken up, at the side pace, then lets the stream go.
  private func send(
    _ walk: FileWalk,
    _ shown: inout TransferReport,
    on link: Link,
    sending: (
      _ stream: SideStream<FileMessage>,
      _ pace: FileSending.Pace,
      _ cancelling: (@escaping @Sendable () -> Void) -> Void,
      _ lingering: @escaping @Sendable () async -> Void,
      _ progress: @escaping @Sendable (UInt64) -> Void,
      _ unreadable: @escaping @Sendable (String) -> Void
    ) async -> FileEnd
  ) async -> FileEnd {
    let stream: SideStream<FileMessage>
    do {
      stream = try await link.openFileStream()
    } catch .notOpened {
      return .notOpened
    } catch {
      return .dropped
    }
    let before =
      switch shown.stage {
      case .sending(let sent, _), .paused(let sent, _): sent
      case .reading, .ended: UInt64(0)
      }
    update(&shown, .sending(sent: before, of: walk.bytes))
    let pause = pause
    let unreadableRoot = Mutex<String?>(nil)
    let end = await sending(
      stream,
      pacing.begin(pause: pause, cancelled: { [weak self] in self?.isCancelled ?? true }),
      { [weak self] cancel in self?.cancelling(cancel) },
      { [weak self] in
        self?.over()
        try? await pause(Self.lingering)
      },
      { [weak self] sent in self?.sent(sent, of: walk.bytes) },
      { root in unreadableRoot.withLock { $0 = root } }
    )
    // A file that couldn't be read is named by what was dropped that holds it, not by the first dropped.
    if let root = unreadableRoot.withLock({ $0 }) {
      shown.name = root
    }
    let (over, handed) = queue.withLock { ($0.over ?? .now, $0.handed) }
    await stream.end()
    pacing.ended(end, handed: handed, of: walk.bytes, over: over)
    return end
  }

  // Tells the other Mac a drop it holds was cancelled while it waited for the connection, so it throws it away now,
  // and waits for it to end its side, for as long as it is given.
  private func tell(_ offer: FileOffer, on link: Link) async {
    guard let stream = try? await link.openFileStream() else {
      return
    }
    try? await stream.send(.resume(FileResume(offer: offer)))
    try? await stream.send(.failed(.cancelled))
    try? await stream.finish()
    let pause = pause
    await withTaskGroup(of: Void.self) { group in
      group.addTask {
        while (try? await stream.next()) != nil {}
      }
      group.addTask {
        try? await pause(Self.lingering)
      }
      await group.next()
      group.cancelAll()
    }
    await stream.end()
  }

  // The transfer's sending is over, and the other Mac is given time to end its side.
  private nonisolated func over() {
    queue.withLock { $0.over = .now }
  }

  private nonisolated var isCancelled: Bool {
    queue.withLock { $0.cancelled }
  }

  // A cancel that came before the transfer could be told is passed on at once.
  private nonisolated func cancelling(_ cancel: @escaping @Sendable () -> Void) {
    let already = queue.withLock { queue in
      queue.cancel = cancel
      return queue.cancelled
    }
    if already {
      cancel()
    }
  }

  // The bytes handed so far, shown a whole percent at a time and never fewer than shown before: a transfer taken up
  // starts a little behind where it was cut, and one whose file goes again from its start starts from that file.
  private nonisolated func sent(_ bytes: UInt64, of total: UInt64) {
    let shown = queue.withLock { queue -> TransferReport? in
      queue.handed = bytes
      guard var current = queue.current, case .sending(let before, _) = current.stage,
        bytes > before, Self.whole(before, of: total) != Self.whole(bytes, of: total) || bytes == total
      else {
        return nil
      }
      current.stage = .sending(sent: bytes, of: total)
      queue.current = current
      return current
    }
    if let shown {
      report(shown)
    }
  }

  // A new run of a transfer: nothing cancelled yet, and the paste it is, if it is one. One that had got somewhere
  // keeps its card, which says how far, until it sends again.
  private func start(_ shown: inout TransferReport, holding: Int?) {
    queue.withLock { queue in
      queue.cancelled = false
      queue.cancel = nil
      queue.handed = 0
      queue.over = nil
      queue.holding = holding
    }
    guard case .reading = shown.stage else {
      return
    }
    update(&shown, .reading)
  }

  private func update(_ shown: inout TransferReport, _ stage: TransferReport.Stage) {
    shown.stage = stage
    let ended = if case .ended = stage { true } else { false }
    shown = queue.withLock { [shown] queue in
      var current = shown
      current.waiting = queue.waiting.count
      if !ended, let number = queue.holding {
        current.hold = queue.holds[number]?.hold
      }
      queue.current = ended ? nil : current
      if ended {
        queue.cancel = nil
        queue.holding = nil
      }
      return current
    }
    report(shown)
  }

  // Whether the link went under a transfer whose stream failed, given a moment to show it.
  private static func ended(
    _ link: Link,
    after end: FileEnd,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async -> Bool {
    switch end {
    case .cut, .dropped, .notOpened: await link.ends(within: linkEnding, pause: pause)
    case .landed, .refused, .failed: link.hasEnded
    }
  }

  private static func whole(_ bytes: UInt64, of total: UInt64) -> UInt64 {
    total == 0 ? percent : UInt64(Double(bytes) / Double(total) * Double(percent))
  }

  private static func name(of drop: FileDrop) -> String {
    drop.files.first?.lastPathComponent ?? ""
  }
}
