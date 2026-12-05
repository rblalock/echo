import EchoLink
import EchoWire

/// Each file stream the viewer opens, sorted by its first message: an offer of files goes to those arriving, a fetch of
/// what this Mac offered to those leaving, a resume to whichever way its transfer went; an offer of what is dragged out
/// of the picture, which goes only from this Mac, is a bad entry; and anything else, or nothing in time, ends the
/// stream. Each stream's first message is waited for on its own, so one that says nothing never holds
/// those after it.
enum FileDoor {
  /// How long a new stream is given to say what it is: a viewer sends its first message the moment it opens one.
  static let firstWord = Duration.seconds(5)

  // What a stream's first message said, if anything in time.
  private enum Word {
    case offer(FileOffer)
    case fetch(FileFetch)
    case resume(FileResume)
    case other
  }

  /// Sorts each stream until the session stops taking them, then ends both ways out.
  ///
  /// - Parameters:
  ///   - streams: The file lane's streams.
  ///   - pause: Waits out ``firstWord``; the clock's sleep outside tests.
  ///   - arriving: Where an offer, or the resume of a drop, goes, with its stream.
  ///   - leaving: Where a fetch, or the resume of one, goes, with its stream.
  static func sort(
    _ streams: AsyncStream<SideStream<FileMessage>>,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    arriving: AsyncStream<(SideStream<FileMessage>, Arrivals.Opening)>.Continuation,
    leaving: AsyncStream<(SideStream<FileMessage>, Offers.Opening)>.Continuation
  ) async {
    await withDiscardingTaskGroup { group in
      for await stream in streams {
        group.addTask {
          switch await word(on: stream, pause: pause) {
          case .offer(let offer) where offer.purpose == .dragged:
            try? await stream.send(.failed(.badEntry))
            await stream.end()
          case .offer(let offer):
            arriving.yield((stream, .offer(offer)))
          case .fetch(let fetch):
            leaving.yield((stream, .fetch(fetch)))
          case .resume(let resume) where resume.sharedMacReceives:
            arriving.yield((stream, .resume(resume)))
          case .resume(let resume):
            leaving.yield((stream, .resume(resume)))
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
        case .resume(let resume): .resume(resume)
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
