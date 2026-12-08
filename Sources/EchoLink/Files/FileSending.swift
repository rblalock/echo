import EchoWire
import Foundation

/// The sender's side of one transfer: the offer, then on accept the steps ``FileMaking`` makes beside it, entries and
/// file bytes as they are or packed blocks, within the receiver's credit and at the side pace, then done, then what the
/// receiver says became of it. Credit and the pace count bytes on the wire; progress counts the files' own bytes. A
/// transfer the link cut is taken up by ``resume(_:as:on:source:pace:cancelling:lingering:progress:)``.
public enum FileSending {
  /// How the sender keeps to the side pace.
  public struct Pace: Sendable {
    /// The next piece's size, in bytes.
    public var piece: @Sendable () -> Int
    /// Bytes left; returns how long after them the next may follow, in nanoseconds.
    public var sent: @Sendable (Int) -> UInt64
    /// Waits this many nanoseconds; throws once the person cancelled the transfer.
    public var wait: @Sendable (UInt64) async throws -> Void
    /// The most bytes of entries and data that may sit unread now, within the credit window.
    public var unread: @Sendable () -> Int
    /// Whether the person cancelled, asked between pieces that need no wait.
    public var cancelled: @Sendable () -> Bool
    /// The pace's rate now, in bytes a second, which packing is judged against.
    public var rate: @Sendable () -> Int

    /// Creates a pace from its parts.
    ///
    /// - Parameters:
    ///   - piece: The next piece's size.
    ///   - sent: Counts bytes that left, and gives the wait after them.
    ///   - wait: Waits.
    ///   - unread: The most that may sit unread now; the whole window unless said.
    ///   - cancelled: Whether the person cancelled; never unless said.
    ///   - rate: The pace's rate; the side pace's first unless said.
    public init(
      piece: @escaping @Sendable () -> Int,
      sent: @escaping @Sendable (Int) -> UInt64,
      wait: @escaping @Sendable (UInt64) async throws -> Void,
      unread: @escaping @Sendable () -> Int = { FileCredit.window },
      cancelled: @escaping @Sendable () -> Bool = { false },
      rate: @escaping @Sendable () -> Int = { SidePace().bytesPerSecond }
    ) {
      self.piece = piece
      self.sent = sent
      self.wait = wait
      self.unread = unread
      self.cancelled = cancelled
      self.rate = rate
    }
  }

  // Waits shorter than this are added up rather than slept one by one: a folder of small files would otherwise sleep
  // once per entry.
  private static let leastWait = Duration.milliseconds(2)
  // How far behind its schedule the sender may catch up at once, sending without waiting: 10 ms of the rate, so time
  // lost is made up without a burst in front of a frame.
  private static let catchUp = Duration.milliseconds(10)

  // What the sender hears while it sends: a message from the receiver, the end of the receiver's direction, or the
  // person cancelling.
  private enum Heard {
    case message(FileMessage)
    case ended
    case cancelled
  }

  // Which of the transfer's tasks finished: the reader, the maker, the sender with how it ended, or the wait for the
  // receiver to end its direction once the transfer was over.
  private enum Finished {
    case read
    case made
    case sent(FileEnd)
    case lingered
  }

  /// Sends a walk: what was dropped.
  ///
  /// The person cancels through `pace`'s wait, which throws, and through the call `cancelling` is handed, which wakes
  /// a sender waiting for credit; never by cancelling the task, which would end the stream before the other Mac is
  /// told. Cancelling the task, as the session ending does, cuts a transfer the other Mac took, to be taken up again,
  /// and drops one it hadn't.
  ///
  /// Once it is over, the receiver is given until `lingering` returns to read the last word and end its direction;
  /// then the stream is given up, so a receiver that never ends it can't hold the drops after it.
  ///
  /// - Parameters:
  ///   - walk: The entries.
  ///   - offer: The offer, which counts them.
  ///   - stream: The transfer's stream; the caller ends it after.
  ///   - source: Where files are read.
  ///   - pace: The side pace.
  ///   - cancelling: Handed the call that cancels this transfer; a cancel after done changes nothing.
  ///   - lingering: Waits as long as the receiver is given to end its direction once the transfer is over.
  ///   - progress: Told the bytes of files handed to the link so far; the pace is told the bytes on the wire.
  ///   - unreadable: Told the name of what was dropped that holds a file that couldn't be read, as the transfer fails.
  /// - Returns: How it ended.
  public static func send(
    _ walk: FileWalk,
    as offer: FileOffer,
    on stream: SideStream<FileMessage>,
    source: FileSource,
    pace: Pace,
    cancelling: (@escaping @Sendable () -> Void) -> Void,
    lingering: @escaping @Sendable () async -> Void,
    progress: @escaping @Sendable (_ handed: UInt64) -> Void,
    unreadable: @escaping @Sendable (_ root: String) -> Void = { _ in }
  ) async -> FileEnd {
    do {
      try await stream.send(.offer(offer))
      switch try await stream.next() {
      case .accept:
        break
      // No longer offered answers only a fetch.
      case .refuse(let refusal) where refusal != .gone:
        return .refused(refusal)
      case .failed(let failure):
        return .failed(failure)
      case nil:
        return .dropped
      default:
        return await fail(.badEntry, on: stream)
      }
    } catch {
      return .dropped
    }
    return await run(
      walk,
      from: nil,
      on: stream,
      source: source,
      pace: pace,
      cancelling: cancelling,
      lingering: lingering,
      progress: progress,
      unreadable: unreadable
    )
  }

  /// Takes up a transfer the link cut, on a stream that resumes it: once the receiver says where it stands, the walk
  /// goes on as ``send(_:as:on:source:pace:cancelling:lingering:progress:)`` sends one, after the bytes the receiver
  /// holds when they prove to be the file's own, else from the start of that item. The viewer sent `resume` first: the
  /// caller, when that is this Mac.
  ///
  /// - Parameters:
  ///   - walk: The entries, as they were walked when the transfer began.
  ///   - resume: The resume, which names the offer the walk went as.
  ///   - stream: The stream that resumes it; the caller ends it after.
  ///   - source: Where files are read.
  ///   - pace: The side pace.
  ///   - cancelling: Handed the call that cancels this transfer; a cancel after done changes nothing.
  ///   - lingering: Waits as long as the receiver is given to end its direction once the transfer is over.
  ///   - progress: Told the bytes of files the receiver holds or was handed so far, from where it goes on.
  ///   - unreadable: Told the name of what was dropped that holds a file that couldn't be read, as the transfer fails.
  /// - Returns: How it ended: landed too when it had before the link went, and refused when the receiver holds nothing
  ///   of it or won't take it now.
  public static func resume(
    _ walk: FileWalk,
    as resume: FileResume,
    on stream: SideStream<FileMessage>,
    source: FileSource,
    pace: Pace,
    cancelling: (@escaping @Sendable () -> Void) -> Void,
    lingering: @escaping @Sendable () async -> Void,
    progress: @escaping @Sendable (_ handed: UInt64) -> Void,
    unreadable: @escaping @Sendable (_ root: String) -> Void = { _ in }
  ) async -> FileEnd {
    let start: FileMaking.Start
    do {
      switch try await stream.next() {
      case .held(let held):
        guard walk.items.count == resume.offer.items, let place = FileMaking.Start(held, in: walk) else {
          return await fail(.badEntry, on: stream)
        }
        start = place
      case .landed(let landing) where resume.sharedMacReceives:
        return .landed(landing)
      case .refuse(let refusal) where resume.sharedMacReceives && resume.allows(refusal):
        return .refused(refusal)
      case .failed(let failure):
        return .failed(failure)
      case nil:
        return .dropped
      default:
        return await fail(.badEntry, on: stream)
      }
    } catch {
      return .dropped
    }
    return await run(
      walk,
      from: start,
      on: stream,
      source: source,
      pace: pace,
      cancelling: cancelling,
      lingering: lingering,
      progress: progress,
      unreadable: unreadable
    )
  }

  // One transfer's sending, once the receiver took it: the maker and the sender side by side, and the one reader of
  // the stream.
  private static func run(
    _ walk: FileWalk,
    from start: FileMaking.Start?,
    on stream: SideStream<FileMessage>,
    source: FileSource,
    pace: Pace,
    cancelling: (@escaping @Sendable () -> Void) -> Void,
    lingering: @escaping @Sendable () async -> Void,
    progress: @escaping @Sendable (_ handed: UInt64) -> Void,
    unreadable: @escaping @Sendable (_ root: String) -> Void
  ) async -> FileEnd {
    let (heard, hear) = AsyncStream<Heard>.makeStream()
    cancelling { hear.yield(.cancelled) }
    return await withTaskGroup(of: Finished.self) { group in
      // The one reader of the stream from here: credit, and the receiver's last word. Never cancelled while the
      // transfer runs, as a cancelled receive ends the stream: it ends as the receiver ends its direction, which it
      // does after its last word, or once it reads a failure.
      group.addTask {
        while let message = try? await stream.next() {
          hear.yield(.message(message))
        }
        hear.yield(.ended)
        return .read
      }
      // The maker packs beside the sender at utility priority: under the picture's and the input's queues, never at
      // background, where LZMA packed at a fifth of its speed.
      let ahead = FileAhead()
      group.addTask(priority: .utility) {
        var maker = ahead.maker()
        var making = FileMaking(walk, source: source, rate: pace.rate, from: start)
        let tally = await making.make(into: &maker)
        Log.files.notice("Files packed: \(tally.line, privacy: .public)")
        return .made
      }
      group.addTask {
        var sender = Sender(
          stream: stream,
          heard: heard.makeAsyncIterator(),
          pace: pace,
          progress: progress,
          unreadable: unreadable
        )
        let end = await sender.send(ahead.taker())
        ahead.close()
        Log.files.notice("Files timed, sending \(sender.times.sending, privacy: .public)")
        return .sent(end)
      }
      var end: FileEnd?
      var read = false
      for await finished in group {
        switch finished {
        case .read:
          read = true
          if end != nil {
            group.cancelAll()
          }
        case .sent(let sent):
          end = sent
          if !read {
            group.addTask {
              await lingering()
              return .lingered
            }
          }
        case .lingered:
          group.cancelAll()
        case .made:
          continue
        }
      }
      hear.finish()
      return end ?? .cut
    }
  }

  // Tells the other Mac the transfer failed, and ends this Mac's direction; nothing more is read.
  fileprivate static func fail(_ failure: FileFailure, on stream: SideStream<FileMessage>) async -> FileEnd {
    try? await stream.send(.failed(failure))
    try? await stream.finish()
    return .failed(failure)
  }

  private struct Sender {
    let stream: SideStream<FileMessage>
    var heard: AsyncStream<Heard>.Iterator
    let pace: Pace
    let progress: @Sendable (UInt64) -> Void
    let unreadable: @Sendable (String) -> Void
    var credit = SideCredit()
    // When the next piece is due by the pace.
    var due: ContinuousClock.Instant?
    var handed: UInt64 = 0
    var times = FileTimes()

    init(
      stream: SideStream<FileMessage>,
      heard: AsyncStream<Heard>.Iterator,
      pace: Pace,
      progress: @escaping @Sendable (UInt64) -> Void,
      unreadable: @escaping @Sendable (String) -> Void
    ) {
      self.stream = stream
      self.heard = heard
      self.pace = pace
      self.progress = progress
      self.unreadable = unreadable
    }

    mutating func send(_ taker: FileAhead.Taker) async -> FileEnd {
      var steps = taker
      while true {
        let waited = ContinuousClock.now
        guard let step = await steps.next() else {
          break
        }
        times.making += .now - waited
        // A cancel while the sender waited for the step acts as it comes.
        if pace.cancelled() {
          return await fail(.cancelled, on: stream)
        }
        if let end = await send(step) {
          return end
        }
      }
      // The steps end early only when the session ended under the transfer.
      guard !Task.isCancelled else {
        return .cut
      }
      do {
        try await stream.send(.done)
        try await stream.finish()
      } catch {
        return .cut
      }
      return await last()
    }

    // Sends one step: entries, file bytes cut at the pace, or a block's header then its bytes cut the same way; an end
    // when the transfer ended instead.
    private mutating func send(_ step: FileStep) async -> FileEnd? {
      switch step {
      case .from(let from, let handed):
        return await put(.from(from), handing: handed)
      case .plain(let parts, _):
        for part in parts {
          switch part {
          case .entry(let entry):
            if let end = await put(.entry(entry)) {
              return end
            }
          case .bytes(let bytes):
            let before = handed
            if let end = await cut(bytes, packed: false, handing: { before + UInt64($0) }) {
              return end
            }
          }
        }
        return nil
      case .packed(let block, let bytes, let files):
        if let end = await put(.block(block)) {
          return end
        }
        // Progress through a block is in proportion to its packed bytes, and lands on its files' bytes at its end.
        let before = handed
        let handing: (Int) -> UInt64 = { before + UInt64(files) * UInt64($0) / UInt64(block.packed) }
        return await cut(bytes, packed: true, handing: handing)
      case .unreadable(let root):
        if let root {
          unreadable(root)
        }
        return await fail(.couldntRead, on: stream)
      }
    }

    // Sends bytes in pieces the pace sizes, as data or packed slices, saying the files' bytes handed after the bytes
    // so far.
    private mutating func cut(_ bytes: Data, packed: Bool, handing: (Int) -> UInt64) async -> FileEnd? {
      var at = bytes.startIndex
      while at < bytes.endIndex {
        let end = min(at + min(max(pace.piece(), 1), FileData.longest), bytes.endIndex)
        guard let message = Self.piece(bytes[at..<end], packed: packed) else {
          return await fail(.couldntRead, on: stream)
        }
        at = end
        if let ended = await put(message, handing: handing(at - bytes.startIndex)) {
          return ended
        }
      }
      return nil
    }

    // Sends one entry or piece within the credit and what the pace lets sit unread, waiting for more credit when it is
    // spent, and keeps the pace; an end when the transfer ended instead. A piece says the files' bytes handed so far.
    private mutating func put(_ message: FileMessage, handing total: UInt64? = nil) async -> FileEnd? {
      let cost = SideCredit.cost(of: message)
      let waited = ContinuousClock.now
      while !credit.allows(cost, within: pace.unread()) {
        switch await heard.next(isolation: #isolation) {
        case .message(.credit(let more)) where credit.given(more):
          times.given(Int(more.bytes))
          continue
        case .message(.failed(let failure)):
          return .failed(failure)
        case .cancelled:
          return await fail(.cancelled, on: stream)
        case .ended, nil:
          return .cut
        case .message:
          return await fail(.badEntry, on: stream)
        }
      }
      times.waiting += .now - waited
      let handing = ContinuousClock.now
      do {
        try await stream.send(message)
      } catch {
        return .cut
      }
      times.handing += .now - handing
      times.left(cost)
      // Counted as it leaves, so a piece the person cancels in the wait after it still counts.
      handed = total ?? handed
      progress(handed)
      _ = credit.add(cost)
      // Each piece is due a gap after the one before was due, not a gap after it left: time spent sending, reading and
      // past a sleep's end then counts against the gap. Waiting a gap after each piece sent half the pace's rate on
      // a real link, a short sleep alone running 17–40% long (macOS 27). It never starts further ahead than a wait,
      // so the wait stays within one gap however its sleeps return.
      let now = ContinuousClock.now
      let start = min(max(due ?? now, now - catchUp), now + leastWait)
      let next = start + .nanoseconds(Int64(clamping: pace.sent(cost)))
      due = next
      guard next - now >= leastWait else {
        // Behind schedule nothing waits, so a cancel is asked for here.
        return pace.cancelled() ? await fail(.cancelled, on: stream) : nil
      }
      do {
        try await pace.wait(UInt64((next - now) / .nanoseconds(1)))
      } catch {
        // The wait throws for the person's cancel, or as the session ending cancels this task, which cuts the transfer.
        return pace.cancelled() ? await fail(.cancelled, on: stream) : .cut
      }
      times.pacing += .now - now
      return nil
    }

    private static func piece(_ bytes: Data, packed: Bool) -> FileMessage? {
      if packed {
        guard let slice = FilePacked(bytes) else {
          return nil
        }
        return .packed(slice)
      }
      guard let data = FileData(bytes) else {
        return nil
      }
      return .data(data)
    }

    // After done: the receiver's word, past any credit still on its way. A cancel now comes too late to change it.
    private mutating func last() async -> FileEnd {
      while let reply = await heard.next(isolation: #isolation) {
        switch reply {
        case .message(.landed(let landing)):
          return .landed(landing)
        case .message(.failed(let failure)):
          return .failed(failure)
        case .message(.credit), .cancelled:
          continue
        case .message:
          return .failed(.badEntry)
        case .ended:
          return .cut
        }
      }
      return .cut
    }
  }
}
