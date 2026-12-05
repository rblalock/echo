import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoLink

// A receiver the person cancels, and how far ahead of what it has taken a receiver reads.
struct FileReceivingCancelTests {
  private static func path(_ parts: String...) throws -> WirePath {
    try #require(WirePath(parts))
  }

  // Half a file of eight bytes: its entry and four of its bytes.
  private static func halfFile() throws -> (messages: [FileMessage], offer: FileOffer) {
    let file = try #require(FileEntry(path: try path("a"), changed: 0, item: .file(size: 8, runs: false)))
    let four = FileMessage.data(try #require(FileData(Data("1234".utf8))))
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 8, name: "a"))
    return ([.entry(file), four], offer)
  }

  // The receiver's end of a stream whose sender sends these messages and then nothing, as a stalled Mac does, until
  // `ends` gives it the word to end its direction, as a sender told of a failure does. Each read the receiver begins
  // is counted, each one cut short is too, and what the receiver sends is kept.
  private static func stalled(
    after messages: [FileMessage],
    ends: AsyncStream<Void> = AsyncStream { $0.finish() },
    reads: Recorder<Int>,
    cuts: Recorder<Int> = Recorder(),
    told: Recorder<FileMessage>
  ) -> SideStream<FileMessage> {
    let waiting = Mutex(messages.map { $0.encoded() })
    return SideStream<FileMessage>(
      send: { bytes in
        let kind = bytes[bytes.startIndex + Framing.headerSize - 1]
        if let message = try? FileMessage.decode(kind: kind, body: bytes.dropFirst(Framing.headerSize)) {
          told.record(message)
        }
      },
      receive: { (_: Int) async throws(LinkError) -> (kind: UInt8, body: Data)? in
        reads.record(reads.all.count + 1)
        if let next = waiting.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) {
          return (next[next.startIndex + Framing.headerSize - 1], next.dropFirst(Framing.headerSize))
        }
        for await _ in ends {
          return nil
        }
        cuts.record(reads.all.count)
        throw .closed
      },
      finish: {},
      end: {}
    )
  }

  // Receives half a file from a sender that then stalls, cancels once the receiver waits for more, and lets the sender
  // end its direction once the receiver has told it: how it ended, how many reads were cut short, and where it was
  // written.
  private static func cancel(
    endingTold: Bool,
    lingering: @escaping @Sendable () async -> Void
  ) async throws -> (arrival: FileArrival, cuts: Int, target: FileTree) {
    let (messages, offer) = try halfFile()
    let reads = Recorder<Int>()
    let cuts = Recorder<Int>()
    let told = Recorder<FileMessage>()
    let (ends, end) = AsyncStream<Void>.makeStream()
    let stream = stalled(after: messages, ends: ends, reads: reads, cuts: cuts, told: told)
    let target = FileTree()
    let cancels = Recorder<@Sendable () -> Void>()
    async let arrival = FileReceiving.receive(
      offer,
      on: stream,
      into: target.store(at: "/in"),
      cancelling: cancels.record,
      lingering: lingering
    )
    await eventually { reads.all.count == messages.count + 1 }
    let cancel = try #require(cancels.last)
    cancel()
    await eventually { told.last == .failed(.cancelled) }
    // Long enough for a receiver that doesn't wait to have cut its read short.
    for _ in 0..<1_000 {
      await Task.yield()
    }
    if endingTold {
      end.yield()
    }
    return (await arrival, cuts.all.count, target)
  }

  @Test("a receiver the person cancels tells the sender at once and keeps nothing, waiting for its read to come back")
  func cancelled() async throws {
    // The wait never runs out: the read comes back as the sender, told, ends its direction.
    let (arrival, cuts, target) = try await Self.cancel(
      endingTold: true,
      lingering: { try? await ManualClock.never(.seconds(1)) }
    )
    #expect(arrival == .failed(.cancelled))
    #expect(cuts == 0)
    #expect(target.events.last == "discard /in")
  }

  @Test("a sender that never answers a cancel holds the receiver only until the wait for it runs out")
  func cancelledSilent() async throws {
    let waited = Recorder<Bool>()
    let (arrival, cuts, target) = try await Self.cancel(endingTold: false, lingering: { waited.record(true) })
    #expect(arrival == .failed(.cancelled))
    #expect(waited.all == [true])
    #expect(cuts == 1)
    #expect(target.events.last == "discard /in")
  }

  @Test("a receiver asks for the next message only once it has taken the last, so no more than one waits unread")
  func oneAhead() async throws {
    let bytes = Data.noise(5 * FileData.longest)
    let file = try #require(
      FileEntry(path: try Self.path("a"), changed: 0, item: .file(size: UInt64(bytes.count), runs: false))
    )
    let data = try stride(from: 0, to: bytes.count, by: FileData.longest)
      .map { FileMessage.data(try #require(FileData(bytes[$0..<$0 + FileData.longest]))) }
    let reads = Recorder<Int>()
    let stream = Self.stalled(after: [.entry(file)] + data + [.done], reads: reads, told: Recorder())
    // The reads begun as each piece is written.
    let seen = Recorder<Int>()
    let target = FileTree()
    var store = target.store(at: "/in")
    let open = store.file
    store.file = { path in
      open(path)
        .map { opened in
          FileWrite(
            write: { bytes in
              seen.record(reads.all.count)
              return opened.write(bytes)
            },
            close: opened.close
          )
        }
    }
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: UInt64(bytes.count), name: "a"))
    #expect(await FileReceiving.receive(offer, on: stream, into: store) == .arrived(["a"]))
    #expect(seen.all == [2, 3, 4, 5, 6])
  }
}
