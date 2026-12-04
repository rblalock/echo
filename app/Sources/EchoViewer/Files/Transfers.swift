import EchoLink
import EchoWire
import Foundation
import Synchronization

/// The files the person drops on the picture, or pastes, in one visit, sent one transfer at a time, a later one waiting
/// its turn, at the side pace the visit's clock probes set. A transfer under way when the link drops fails, and so do
/// those waiting: nothing is tried again.
public actor Transfers {
  private struct Queue {
    var waiting: [FileDrop] = []
    var current: TransferReport?
    // Wakes the session's loop when a drop comes.
    var wake: AsyncStream<Void>.Continuation?
    var cancel: (@Sendable () -> Void)?
    var cancelled = false
    // The bytes of files the transfer under way handed to the link so far, the bytes on the wire that carried them,
    // and when its sending was over, if the other Mac was then given time to end its side.
    var handed: UInt64 = 0
    var wire: UInt64 = 0
    var over: ContinuousClock.Instant?
    // Each paste's hold until its transfer ends, by the paste's number, the last one given, and the one under way.
    var holds: [Int: Holding] = [:]
    var pastes = 0
    var holding: Int?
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

  private let source: FileSource
  private let report: @Sendable (TransferReport) -> Void
  private let pause: @Sendable (Duration) async throws -> Void
  private let pace = Mutex(SidePace())
  private let queue = Mutex(Queue())
  // The pace through the transfer under way, for its log line.
  private let trace = Mutex<PaceTrace?>(nil)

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
    let (wake, current) = queue.withLock { queue in
      queue.waiting.append(drop)
      queue.current?.waiting = queue.waiting.count
      return (queue.wake, queue.current)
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

  /// Cancels the transfer under way, if cancelling still changes anything; those waiting go on.
  public nonisolated func cancel() {
    let cancel = queue.withLock { queue -> (@Sendable () -> Void)? in
      guard queue.current?.isCancellable == true, !queue.cancelled else {
        return nil
      }
      queue.cancelled = true
      return queue.cancel
    }
    cancel?()
  }

  /// A clock probe came back, which sets the pace.
  ///
  /// - Parameters:
  ///   - roundTrip: Its round trip, without the time the other Mac held it.
  ///   - at: When it came back, in host time.
  public nonisolated func heard(_ roundTrip: Duration, at: UInt64) {
    let nanoseconds = roundTrip / .nanoseconds(1)
    let now = pace.withLock { pace in
      pace.heard(UInt64(max(0, nanoseconds)), at: at)
      return pace
    }
    let wire = queue.withLock { $0.wire }
    trace.withLock { $0?.note(now, wire: wire, at: at) }
  }

  /// Sends what is dropped on the link of one session, until it is cancelled; then whatever was under way or waiting
  /// fails, as the link went.
  ///
  /// - Parameter link: The session's link.
  func serve(_ link: Link) async {
    let (wakes, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    queue.withLock { $0.wake = wake }
    var waking = wakes.makeAsyncIterator()
    while !Task.isCancelled {
      guard let drop = next() else {
        _ = await waking.next(isolation: #isolation)
        continue
      }
      await send(drop, on: link)
    }
    let left = queue.withLock { queue in
      defer {
        queue.waiting = []
        queue.wake = nil
      }
      return queue.waiting
    }
    for drop in left {
      report(
        TransferReport(
          name: Self.name(of: drop),
          count: drop.files.count,
          stage: .ended(.dropped),
          purpose: drop.purpose,
          hold: settle(drop, .dropped)
        )
      )
      drop.finished()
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

  private func next() -> FileDrop? {
    queue.withLock { queue in
      queue.waiting.isEmpty ? nil : queue.waiting.removeFirst()
    }
  }

  private func send(_ drop: FileDrop, on link: Link) async {
    defer { drop.finished() }
    var shown = TransferReport(
      name: Self.name(of: drop),
      count: drop.files.count,
      stage: .reading,
      purpose: drop.purpose
    )
    start(&shown, holding: drop.hold)
    let end = await transfer(drop, &shown, on: link)
    shown.hold = settle(drop, end)
    update(&shown, .ended(end))
  }

  private func transfer(_ drop: FileDrop, _ shown: inout TransferReport, on link: Link) async -> FileEnd {
    let source = drop.source ?? source
    let walk = FileWalk(drop.files, source: source)
    shown.name = walk.roots.first ?? shown.name
    shown.linksLeftOut = walk.linksLeftOut
    shown.bytes = walk.bytes
    if let unreadable = walk.unreadable {
      shown.name = unreadable
      return .failed(.couldntRead)
    }
    guard !walk.tooMany else {
      return .refused(.tooManyItems)
    }
    guard !isCancelled else {
      return .failed(.cancelled)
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
      return .failed(.couldntRead)
    }
    let stream: SideStream<FileMessage>
    do {
      stream = try await link.openFileStream()
    } catch .notOpened {
      return .notOpened
    } catch {
      return .dropped
    }
    update(&shown, .sending(sent: 0, of: walk.bytes))
    let began = (at: ContinuousClock.now, cuts: pace.withLock { $0.cuts })
    trace.withLock { $0 = PaceTrace(cuts: began.cuts) }
    let end = await FileSending.send(
      walk,
      as: offer,
      on: stream,
      source: source,
      pace: pacing(),
      cancelling: { [weak self] cancel in self?.cancelling(cancel) },
      lingering: { [weak self, pause] in
        self?.over()
        try? await pause(Self.lingering)
      },
      progress: { [weak self] sent, wire in self?.sent(sent, wire: wire, of: walk.bytes) }
    )
    let over = queue.withLock { $0.over } ?? .now
    await stream.end()
    let ended = Task.isCancelled ? FileEnd.dropped : end
    logPace(ended, of: walk.bytes, from: began, until: over)
    let line = trace.withLock { trace in
      defer { trace = nil }
      return trace?.line ?? ""
    }
    Log.files.notice(
      "Files paced, a second each as rate/sent KB/s, queue/target+base ms, cuts: \(line, privacy: .public)"
    )
    return ended
  }

  // How fast a transfer went, by the bytes it handed to the link until its sending was over and the bytes on the wire
  // that carried them, packed or not, how it ended, and where the pace ended with the cuts it made meanwhile, so a
  // slow one can be told from the link's own speed and a cancelled one isn't counted whole: sizes and rates only,
  // never a name.
  private nonisolated func logPace(
    _ end: FileEnd,
    of total: UInt64,
    from began: (at: ContinuousClock.Instant, cuts: Int),
    until over: ContinuousClock.Instant
  ) {
    let taken = over - began.at
    let milliseconds = max(1, taken.components.seconds * 1000 + taken.components.attoseconds / 1_000_000_000_000_000)
    let (handed, wire) = queue.withLock { ($0.handed, $0.wire) }
    let megabytes = Double(wire) / 1_000_000
    let (rate, cuts) = pace.withLock { ($0.bytesPerSecond, $0.cuts - began.cuts) }
    let outcome =
      switch end {
      case .landed: "sent"
      case .failed(.cancelled): "cancelled"
      case .refused, .failed, .dropped, .notOpened: "failed"
      }
    Log.files.notice(
      """
      Files \(outcome, privacy: .public): \(handed, privacy: .public) of \(total, privacy: .public) bytes in \
      \(milliseconds, privacy: .public) ms, \(Int64(clamping: handed) / milliseconds, privacy: .public) KB/s; \
      \(megabytes, format: .fixed(precision: 1), privacy: .public) MB on the wire; \
      pace now \(rate / 1000, privacy: .public) KB/s, \(cuts, privacy: .public) cuts
      """
    )
  }

  // The side pace, kept between transfers, and a wait the person's cancel cuts short.
  private func pacing() -> FileSending.Pace {
    FileSending.Pace(
      piece: { [weak self] in self?.piece() ?? SidePace().piece },
      sent: { [weak self] bytes in self?.paced(bytes) ?? 0 },
      wait: { [weak self, pause] nanoseconds in
        guard self?.isCancelled == false else {
          throw CancellationError()
        }
        try await pause(.nanoseconds(Int64(clamping: nanoseconds)))
        guard self?.isCancelled == false else {
          throw CancellationError()
        }
      },
      unread: { [weak self] in self?.unread() ?? SidePace().unread },
      cancelled: { [weak self] in self?.isCancelled ?? true },
      rate: { [weak self] in self?.rate() ?? SidePace().bytesPerSecond }
    )
  }

  // The transfer's sending is over, and the other Mac is given time to end its side.
  private nonisolated func over() {
    queue.withLock { $0.over = .now }
  }

  private nonisolated func piece() -> Int {
    pace.withLock { $0.piece }
  }

  private nonisolated func unread() -> Int {
    pace.withLock { $0.unread }
  }

  private nonisolated func rate() -> Int {
    pace.withLock { $0.bytesPerSecond }
  }

  private nonisolated func paced(_ bytes: Int) -> UInt64 {
    pace.withLock { pace in
      pace.sent(bytes)
      return pace.gap(after: bytes)
    }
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

  private nonisolated func sent(_ bytes: UInt64, wire: UInt64, of total: UInt64) {
    let shown = queue.withLock { queue -> TransferReport? in
      queue.handed = bytes
      queue.wire = wire
      guard var current = queue.current, case .sending(let before, _) = current.stage,
        Self.whole(before, of: total) != Self.whole(bytes, of: total) || bytes == total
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

  // A new transfer: nothing cancelled yet, and the paste it is, if it is one.
  private func start(_ shown: inout TransferReport, holding: Int?) {
    queue.withLock { queue in
      queue.cancelled = false
      queue.cancel = nil
      queue.handed = 0
      queue.wire = 0
      queue.over = nil
      queue.holding = holding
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

  private static func whole(_ bytes: UInt64, of total: UInt64) -> UInt64 {
    total == 0 ? percent : UInt64(Double(bytes) / Double(total) * Double(percent))
  }

  private static func name(of drop: FileDrop) -> String {
    drop.files.first?.lastPathComponent ?? ""
  }
}
