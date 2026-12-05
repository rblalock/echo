import EchoLink
import EchoWire

/// Each file stream the viewer opens, sorted by its first message: an offer of files goes to those arriving, a fetch of
/// what this Mac offered to those leaving, and anything else, or nothing in time, ends the stream. Each stream's first
/// message is waited for on its own, so one that says nothing never holds those after it.
enum FileDoor {
  /// How long a new stream is given to say what it is: a viewer sends its first message the moment it opens one.
  static let firstWord = Duration.seconds(5)

  // What a stream's first message said, if anything in time.
  private enum Word {
    case offer(FileOffer)
    case fetch(FileFetch)
    case other
  }

  /// Sorts each stream until the session stops taking them, then ends both ways out.
  ///
  /// - Parameters:
  ///   - streams: The file lane's streams.
  ///   - pause: Waits out ``firstWord``; the clock's sleep outside tests.
  ///   - arriving: Where an offer goes, with its stream.
  ///   - leaving: Where a fetch goes, with its stream.
  static func sort(
    _ streams: AsyncStream<SideStream<FileMessage>>,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    arriving: AsyncStream<(SideStream<FileMessage>, FileOffer)>.Continuation,
    leaving: AsyncStream<(SideStream<FileMessage>, FileFetch)>.Continuation
  ) async {
    await withDiscardingTaskGroup { group in
      for await stream in streams {
        group.addTask {
          switch await word(on: stream, pause: pause) {
          case .offer(let offer):
            arriving.yield((stream, offer))
          case .fetch(let fetch):
            leaving.yield((stream, fetch))
          case .other:
            await stream.end()
          }
        }
      }
    }
    arriving.finish()
    leaving.finish()
  }

  // The first message, or nothing once ``firstWord`` has passed: the read is then cut short, which ends a stream that
  // is being given up anyway.
  private static func word(
    on stream: SideStream<FileMessage>,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async -> Word {
    await withTaskGroup(of: Word.self) { group in
      group.addTask {
        switch try? await stream.next() {
        case .offer(let offer): .offer(offer)
        case .fetch(let fetch): .fetch(fetch)
        default: .other
        }
      }
      group.addTask {
        try? await pause(firstWord)
        return .other
      }
      let word = await group.next() ?? .other
      group.cancelAll()
      return word
    }
  }
}
