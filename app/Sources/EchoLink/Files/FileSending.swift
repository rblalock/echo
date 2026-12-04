import EchoWire
import Foundation

/// The sender's side of one transfer: the offer, then on accept each entry and a file's bytes as data or packed slices
/// (``FilePieces``), within the receiver's credit and at the side pace, then done, then what the receiver says became
/// of it. Credit and the pace count bytes on the wire; progress counts the files' own bytes.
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

    /// Creates a pace from its parts.
    ///
    /// - Parameters:
    ///   - piece: The next piece's size.
    ///   - sent: Counts bytes that left, and gives the wait after them.
    ///   - wait: Waits.
    ///   - unread: The most that may sit unread now; the whole window unless said.
    ///   - cancelled: Whether the person cancelled; never unless said.
    public init(
      piece: @escaping @Sendable () -> Int,
      sent: @escaping @Sendable (Int) -> UInt64,
      wait: @escaping @Sendable (UInt64) async throws -> Void,
      unread: @escaping @Sendable () -> Int = { FileCredit.window },
      cancelled: @escaping @Sendable () -> Bool = { false }
    ) {
      self.piece = piece
      self.sent = sent
      self.wait = wait
      self.unread = unread
      self.cancelled = cancelled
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

  // Which of the transfer's tasks finished: the reader, the sender with how it ended, or the wait for the receiver to
  // end its direction once the transfer was over.
  private enum Finished {
    case read
    case sent(FileEnd)
    case lingered
  }

  /// Sends a walk: what was dropped.
  ///
  /// The person cancels through `pace`'s wait, which throws, and through the call `cancelling` is handed, which wakes
  /// a sender waiting for credit; never by cancelling the task, which would end the stream before the other Mac is
  /// told. Cancelling the task, as the session ending does, drops the transfer.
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
  ///   - progress: Told the bytes of files handed to the link so far, and the bytes on the wire that carried them and
  ///     their entries.
  /// - Returns: How it ended.
  public static func send(
    _ walk: FileWalk,
    as offer: FileOffer,
    on stream: SideStream<FileMessage>,
    source: FileSource,
    pace: Pace,
    cancelling: (@escaping @Sendable () -> Void) -> Void,
    lingering: @escaping @Sendable () async -> Void,
    progress: @escaping @Sendable (_ handed: UInt64, _ wire: UInt64) -> Void
  ) async -> FileEnd {
    do {
      try await stream.send(.offer(offer))
      switch try await stream.next() {
      case .accept:
        break
      case .refuse(let refusal):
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
      group.addTask {
        var sender = Sender(stream: stream, heard: heard.makeAsyncIterator(), pace: pace, progress: progress)
        let end = await sender.send(walk, source: source)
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
        }
      }
      hear.finish()
      return end ?? .dropped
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
    let progress: @Sendable (UInt64, UInt64) -> Void
    var credit = SideCredit()
    // When the next piece is due by the pace.
    var due: ContinuousClock.Instant?
    var handed: UInt64 = 0
    var wire: UInt64 = 0
    var times = FileTimes()

    init(
      stream: SideStream<FileMessage>,
      heard: AsyncStream<Heard>.Iterator,
      pace: Pace,
      progress: @escaping @Sendable (UInt64, UInt64) -> Void
    ) {
      self.stream = stream
      self.heard = heard
      self.pace = pace
      self.progress = progress
    }

    mutating func send(_ walk: FileWalk, source: FileSource) async -> FileEnd {
      for item in walk.items {
        if let end = await put(.entry(item.entry)) {
          return end
        }
        guard case .file(let size, _) = item.entry.item, size > 0 else {
          continue
        }
        guard let url = item.source, let file = source.open(url) else {
          return await fail(.couldntRead, on: stream)
        }
        defer { file.close() }
        let before = handed
        do {
          let pieces = try FilePieces(file, size: size)
          while let message = try pieces.next(pace.piece()) {
            if let end = await put(message, handing: before + pieces.taken) {
              return end
            }
          }
        } catch {
          return await fail(.couldntRead, on: stream)
        }
      }
      do {
        try await stream.send(.done)
        try await stream.finish()
      } catch {
        return .dropped
      }
      return await last()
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
          return .dropped
        case .message:
          return await fail(.badEntry, on: stream)
        }
      }
      times.waiting += .now - waited
      let handing = ContinuousClock.now
      do {
        try await stream.send(message)
      } catch {
        return .dropped
      }
      times.handing += .now - handing
      times.left(cost)
      // Counted as it leaves, so a piece the person cancels in the wait after it still counts.
      handed = total ?? handed
      wire += UInt64(cost)
      progress(handed, wire)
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
        return await fail(.cancelled, on: stream)
      }
      times.pacing += .now - now
      return nil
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
          return .dropped
        }
      }
      return .dropped
    }
  }
}
