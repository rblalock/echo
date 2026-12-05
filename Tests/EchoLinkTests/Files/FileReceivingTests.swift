import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoLink

// A sender that broke the rules of packed blocks: each transfer ends in a bad entry, told to the sender, with the store
// thrown away.
struct FileReceivingTests {
  // A file of log lines, which packs many times smaller, its entry first.
  private static let bytes = Data.logLines(200_000)

  private static func path(_ parts: String...) throws -> WirePath {
    try #require(WirePath(parts))
  }

  private static func entry(_ size: Int, at path: WirePath) throws -> FileMessage {
    .entry(try #require(FileEntry(path: path, changed: 0, item: .file(size: UInt64(size), runs: false))))
  }

  // The file's entry and data, in pieces of the largest size.
  private static func file(_ bytes: Data = Self.bytes) throws -> [FileMessage] {
    var messages = [try entry(bytes.count, at: try path("a"))]
    for start in stride(from: bytes.startIndex, to: bytes.endIndex, by: FileData.longest) {
      let end = min(start + FileData.longest, bytes.endIndex)
      messages.append(.data(try #require(FileData(bytes[start..<end]))))
    }
    return messages
  }

  // Packed bytes as slices of the largest size.
  private static func slices(_ packed: Data) throws -> [FileMessage] {
    try stride(from: packed.startIndex, to: packed.endIndex, by: FileData.longest)
      .map { start in
        .packed(try #require(FilePacked(packed[start..<min(start + FileData.longest, packed.endIndex)])))
      }
  }

  private static func header(_ method: FileMethod, unpacked: Int, packed: Int) throws -> FileMessage {
    .block(try #require(FileBlock(method: method, unpacked: unpacked, packed: packed)))
  }

  // Bytes packed, and the header that says what they unpack to, which may lie.
  private static func block(
    _ bytes: Data,
    with method: FileMethod = .lzfse,
    unpacked: Int? = nil
  ) throws -> (header: FileMessage, packed: Data) {
    let packed = try #require(FilePacking.pack(bytes, with: method, room: bytes.count))
    return (try header(method, unpacked: unpacked ?? bytes.count, packed: packed.count), packed)
  }

  // These messages packed as one block: its header, then its slices.
  private static func packed(_ messages: [FileMessage], with method: FileMethod = .lzfse) throws -> [FileMessage] {
    let (header, packed) = try block(FileBlock.bytes(of: messages), with: method)
    return [header] + (try slices(packed))
  }

  // Receives these messages, framed as given, then done, for an offer of one item of `size` bytes unless said.
  private static func receive(
    _ messages: [FileMessage],
    items: UInt32 = 1,
    size: Int = Self.bytes.count
  ) async throws -> (arrival: FileArrival, target: FileTree, written: Int) {
    let all = messages + [.done]
    return try await receive(raw: all.map { $0.encoded() }, items: items, size: size)
  }

  private static func receive(
    raw: [Data],
    items: UInt32 = 1,
    size: Int = Self.bytes.count
  ) async throws -> (arrival: FileArrival, target: FileTree, written: Int) {
    let target = FileTree()
    // Every byte any file was given, counted as it is written.
    let written = Mutex(0)
    var store = target.store(at: "/in")
    let file = store.file
    store.file = { path in
      file(path)
        .map { opened in
          FileWrite(
            write: { bytes in
              written.withLock { $0 += bytes.count }
              return opened.write(bytes)
            },
            close: opened.close
          )
        }
    }
    let offer = try #require(FileOffer(purpose: .dropped, items: items, bytes: UInt64(size), name: "a"))
    let waiting = Mutex(raw)
    let told = Mutex<[FileMessage]>([])
    let stream = SideStream<FileMessage>(
      send: { bytes in
        let kind = bytes[bytes.startIndex + Framing.headerSize - 1]
        if let message = try? FileMessage.decode(kind: kind, body: bytes.dropFirst(Framing.headerSize)) {
          told.withLock { $0.append(message) }
        }
      },
      receive: { _ in
        guard let next = waiting.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) else {
          return nil
        }
        return (next[next.startIndex + Framing.headerSize - 1], next.dropFirst(Framing.headerSize))
      },
      finish: {},
      end: {}
    )
    let arrival = await FileReceiving.receive(offer, on: stream, into: store)
    if arrival != .arrived(["a"]) {
      #expect(arrival == .failed(.badEntry))
      #expect(told.withLock { $0.last } == .failed(.badEntry))
      #expect(target.events.last == "discard /in")
    }
    return (arrival, target, written.withLock { $0 })
  }

  // A block's header as raw bytes, whatever its fields hold: a body of 9 bytes, kind 12, then the fields.
  private static func raw(method: UInt8, unpacked: Int, packed: Int) -> Data {
    let little: (Int) -> [UInt8] = { value in [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) } }
    return Data(little(9) + [12, method] + little(unpacked) + little(packed))
  }

  @Test("a packed slice with no block open fails the transfer as a bad entry")
  func sliceWithoutBlock() async throws {
    let (_, packed) = try Self.block(FileBlock.bytes(of: try Self.file()))
    let slices = try Self.slices(packed)
    #expect(try await Self.receive(slices).arrival == .failed(.badEntry))
  }

  @Test("a block while a block is open fails the transfer as a bad entry")
  func blockInBlock() async throws {
    let messages = try Self.packed(try Self.file())
    #expect(try await Self.receive([messages[0]] + messages).arrival == .failed(.badEntry))
  }

  @Test("an entry, data or done while a block is open fails the transfer, writing nothing of the block")
  func otherKindInBlock() async throws {
    let file = try Self.file()
    let (header, packed) = try Self.block(FileBlock.bytes(of: Array(file.prefix(2))))
    // Before any of its bytes, and one byte short of its end.
    let short = [header] + (try Self.slices(packed.dropLast()))
    for opened in [[header], short] {
      for next in [file[0], file[1], nil] {
        let received = try await Self.receive(opened + (next.map { [$0] } ?? []))
        #expect(received.arrival == .failed(.badEntry))
        #expect(received.written == 0)
      }
    }
  }

  @Test("a slice one byte longer than what is left of its block fails the transfer, writing nothing")
  func sliceTooLong() async throws {
    let (header, packed) = try Self.block(FileBlock.bytes(of: try Self.file()))
    var slices = try Self.slices(packed + Data([0]))
    slices.insert(header, at: 0)
    let received = try await Self.receive(slices)
    #expect(received.arrival == .failed(.badEntry))
    #expect(received.written == 0)
  }

  // The decoder's own refusals (a bomb, bytes cut short or after the end, noise, the other method's) are tested on
  // `FilePacking`; this is that any of them fails the transfer before a byte of the block is written.
  @Test(
    "a block that doesn't unpack to exactly its length fails the transfer, writing nothing, and one that does arrives",
    arguments: FileMethod.allCases
  )
  func unpacksOrFails(_ method: FileMethod) async throws {
    let bytes = FileBlock.bytes(of: try Self.file())
    for (lie, arrives) in [(1, false), (0, true)] {
      let (header, packed) = try Self.block(bytes, with: method, unpacked: bytes.count + lie)
      let received = try await Self.receive([header] + (try Self.slices(packed)))
      #expect((received.arrival == .arrived(["a"])) == arrives)
      #expect(arrives || received.written == 0)
      #expect(!arrives || received.target.node("/in/a") == .file(Self.bytes, runs: false))
    }
  }

  @Test("a block left open, then a whole file sent as it is, then done, fails the transfer, writing nothing")
  func blockLeftOpen() async throws {
    let bytes = FileBlock.bytes(of: try Self.file())
    let (header, _) = try Self.block(bytes)
    let received = try await Self.receive([header] + (try Self.file()))
    #expect(received.arrival == .failed(.badEntry))
    #expect(received.written == 0)
  }

  @Test("a block that holds a done, a credit, a failed or another block fails the transfer, writing nothing")
  func otherKindsInside() async throws {
    let file = try Self.file()
    let credit = FileMessage.credit(try #require(FileCredit(bytes: 1)))
    let inner = try Self.header(.lzfse, unpacked: 100, packed: 10)
    for stray in [FileMessage.done, credit, .failed(.cancelled), inner] {
      let received = try await Self.receive(try Self.packed(Array(file.prefix(2)) + [stray]))
      #expect(received.arrival == .failed(.badEntry))
      #expect(received.written == 0)
    }
  }

  @Test("a block that holds half a message fails the transfer, writing nothing")
  func halfMessage() async throws {
    let file = try Self.file()
    let messages = Array(file.prefix(3))
    let bytes = FileBlock.bytes(of: messages)
    // Cut in the second data's header, and one byte short of its end.
    let second = FileBlock.bytes(of: Array(messages.prefix(2))).count
    for cut in [second + 3, bytes.count - 1] {
      let (header, packed) = try Self.block(bytes.prefix(cut))
      let received = try await Self.receive([header] + (try Self.slices(packed)))
      #expect(received.arrival == .failed(.badEntry))
      #expect(received.written == 0)
    }
  }

  @Test(
    "a block whose data passes its file's size, whose folder hasn't come, or that passes the offer fails the transfer"
  )
  func breaksTheIntake() async throws {
    let small = Data.logLines(1_000)
    let plain = try Self.entry(small.count - 1, at: try Self.path("a"))
    let data = FileMessage.data(try #require(FileData(small)))
    let pastSize = try await Self.receive([plain] + (try Self.packed([data])), size: small.count - 1)
    #expect(pastSize.arrival == .failed(.badEntry))
    #expect(pastSize.written == 0)
    let noFolder = try Self.packed([try Self.entry(small.count, at: try Self.path("f", "a")), data])
    let unfoldered = try await Self.receive(noFolder, size: small.count)
    #expect(unfoldered.arrival == .failed(.badEntry))
    #expect(!unfoldered.target.events.contains("file /in/f/a"))
    #expect(unfoldered.written == 0)
    let pastOffer = try await Self.receive(try Self.packed(try Self.file(small)), size: small.count - 1)
    #expect(pastOffer.arrival == .failed(.badEntry))
    #expect(pastOffer.written == 0)
  }

  @Test("a block with a method not known, or packed to no fewer bytes than it holds, fails the transfer as a bad entry")
  func garbledHeader() async throws {
    let bytes = FileBlock.bytes(of: try Self.file())
    let (_, packed) = try Self.block(bytes)
    let slices = try Self.slices(packed)
    let unknown = Self.raw(method: 3, unpacked: bytes.count, packed: packed.count)
    let notSmaller = Self.raw(method: FileMethod.lzfse.rawValue, unpacked: bytes.count, packed: bytes.count)
    for header in [unknown, notSmaller] {
      let raw = [header] + slices.map { $0.encoded() } + [FileMessage.done.encoded()]
      let received = try await Self.receive(raw: raw)
      #expect(received.arrival == .failed(.badEntry))
      #expect(received.written == 0)
    }
    let header = try Self.header(.lzfse, unpacked: bytes.count, packed: packed.count)
    #expect(
      Self.raw(method: FileMethod.lzfse.rawValue, unpacked: bytes.count, packed: packed.count) == header.encoded()
    )
  }
}
