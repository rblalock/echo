import Foundation
import Testing

@testable import EchoWire

struct FileMessageTests {
  private static func path(_ parts: String...) throws -> WirePath {
    try #require(WirePath(parts))
  }

  @Test("a link that would climb out of the folder its transfer lands in can't be made, and is refused when read")
  func linkClimbsOut() throws {
    let inside = try #require(
      FileEntry(
        path: try Self.path("project", "docs", "latest"),
        changed: 0,
        item: .link(up: 2, path: try Self.path("a"))
      )
    )
    #expect(
      FileEntry(path: try Self.path("project", "latest"), changed: 0, item: .link(up: 2, path: inside.path)) == nil
    )
    var body = FileMessage.entry(inside)
      .encoded()
      .dropFirst(Framing.headerSize)
    let up = body.startIndex + 18 + 1 + ["project", "docs", "latest"].reduce(0) { $0 + 1 + $1.utf8.count }
    body[up] = 3
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: FileEntry.kind, body: body)
    }
  }

  @Test("a folder or a link that says it may run, or has a size, is refused when read")
  func onlyFilesRunOrHaveSize() throws {
    let folder = try #require(FileEntry(path: try Self.path("project"), changed: 0, item: .folder))
    let body = FileMessage.entry(folder)
      .encoded()
      .dropFirst(Framing.headerSize)
    var runs = body
    runs[runs.startIndex + 1] = 1
    var sized = body
    sized[sized.startIndex + 10] = 1
    for bad in [runs, sized] {
      #expect(throws: WireError.unknownValue) {
        try FileMessage.decode(kind: FileEntry.kind, body: bad)
      }
    }
  }

  @Test("file data is never empty and never over 64 KiB, made or read")
  func dataSize() {
    #expect(FileData(Data()) == nil)
    #expect(FileData(Data(count: FileData.longest + 1)) == nil)
    #expect(FileData(Data(count: FileData.longest)) != nil)
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: FileData.kind, body: Data())
    }
  }

  @Test("a packed slice is never empty and never over 64 KiB, made or read, and reads back byte for byte")
  func packedSize() throws {
    #expect(FilePacked(Data()) == nil)
    #expect(FilePacked(Data(count: FileData.longest + 1)) == nil)
    let longest = Data(repeating: 7, count: FileData.longest)
    let packed = FileMessage.packed(try #require(FilePacked(longest)))
    let body = packed.encoded()
      .dropFirst(Framing.headerSize)
    #expect(try FileMessage.decode(kind: FilePacked.kind, body: body) == packed)
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: FilePacked.kind, body: Data())
    }
  }

  @Test("an offer of no items, of more than a hundred thousand, or of a picture and more, can't be made or read")
  func offerItems() throws {
    #expect(FileOffer(purpose: .dropped, items: 0, bytes: 0, name: "a") == nil)
    #expect(FileOffer(purpose: .pastedPicture, items: 2, bytes: 0, name: "a") == nil)
    #expect(FileOffer(purpose: .dropped, items: FileOffer.mostItems + 1, bytes: 0, name: "a") == nil)
    let offer = try #require(FileOffer(purpose: .dropped, items: 1, bytes: 0, name: "a"))
    var body = FileMessage.offer(offer)
      .encoded()
      .dropFirst(Framing.headerSize)
    body[body.startIndex + 5] = 0
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: FileOffer.kind, body: body)
    }
  }

  @Test("a fetch of number 0 can't be made or read")
  func fetchZero() {
    #expect(FileFetch(id: 0) == nil)
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: 9, body: Data(count: 4))
    }
  }

  @Test("a refusal of what is no longer offered is value 6")
  func refusedGone() {
    let bytes = Data([1, 0, 0, 0, 3, 6])
    let refusal = FileMessage.refuse(.gone)
    #expect(refusal.encoded() == bytes)
  }

  @Test("a resume that would take up a drag out of the picture isn't read")
  func resumeOfADrag() throws {
    let offer = try #require(FileOffer(purpose: .dragged, items: 1, bytes: 0, name: "a"))
    let body = FileMessage.resume(FileResume(offer: offer))
      .encoded()
      .dropFirst(Framing.headerSize)
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: 13, body: Data(body))
    }
  }

  @Test("only dropped files say where they were dropped")
  func offerPoint() {
    #expect(FileOffer(purpose: .pastedFiles, x: 1, items: 1, bytes: 0, name: "a") == nil)
    #expect(FileOffer(purpose: .dropped, x: 1, y: 1, items: 1, bytes: 0, name: "a") != nil)
  }

  @Test("credit is never none and never more than one window, made or read")
  func creditSize() {
    #expect(FileCredit(bytes: 0) == nil)
    #expect(FileCredit(bytes: FileCredit.window + 1) == nil)
    let over = UInt32(FileCredit.window + 1)
    let body = Data([0, 8, 16, 24].map { UInt8(truncatingIfNeeded: over >> $0) })
    #expect(throws: WireError.unknownValue) {
      try FileMessage.decode(kind: FileCredit.kind, body: body)
    }
  }

  @Test("an accept or a done with a body, or a kind the file lane doesn't carry, is refused")
  func strayKinds() {
    #expect(throws: WireError.leftover(1)) {
      try FileMessage.decode(kind: 2, body: Data([0]))
    }
    #expect(throws: WireError.unknownKind(16)) {
      try FileMessage.decode(kind: 16, body: Data())
    }
  }

  // A block's body as raw bytes, whatever its fields hold.
  private static func blockBody(method: UInt8, unpacked: Int, packed: Int, after: [UInt8] = []) -> Data {
    let little: (Int) -> [UInt8] = { value in [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) } }
    return Data([method] + little(unpacked) + little(packed) + after)
  }

  @Test("a block names a known method, unpacks to 6 to 1,048,656 bytes and is packed to fewer, made or read")
  func blockFields() throws {
    #expect(FileBlock(method: .lzfse, unpacked: 5, packed: 1) == nil)
    #expect(FileBlock(method: .lzfse, unpacked: FileBlock.longest + 1, packed: 1) == nil)
    for packed in [0, 100, 101] {
      #expect(FileBlock(method: .lzma, unpacked: 100, packed: packed) == nil)
    }
    let shortest = try #require(FileBlock(method: .lzfse, unpacked: 6, packed: 5))
    let longest = try #require(FileBlock(method: .lzma, unpacked: FileBlock.longest, packed: 1))
    for block in [shortest, longest] {
      let body = FileMessage.block(block)
        .encoded()
        .dropFirst(Framing.headerSize)
      #expect(try FileMessage.decode(kind: FileBlock.kind, body: body) == .block(block))
    }
    let bad = [
      Self.blockBody(method: 0, unpacked: 100, packed: 10), Self.blockBody(method: 3, unpacked: 100, packed: 10),
      Self.blockBody(method: 1, unpacked: 5, packed: 1),
      Self.blockBody(method: 1, unpacked: FileBlock.longest + 1, packed: 10),
      Self.blockBody(method: 1, unpacked: 100, packed: 0), Self.blockBody(method: 1, unpacked: 100, packed: 100),
      Self.blockBody(method: 1, unpacked: 100, packed: 101),
    ]
    for body in bad {
      #expect(throws: WireError.unknownValue) {
        try FileMessage.decode(kind: FileBlock.kind, body: body)
      }
    }
    #expect(throws: WireError.leftover(1)) {
      try FileMessage.decode(
        kind: FileBlock.kind,
        body: Self.blockBody(method: 1, unpacked: 100, packed: 10, after: [0])
      )
    }
  }

  // A folder's entry and a file's, with two pieces of data.
  private static func held() throws -> [FileMessage] {
    let folder = try #require(FileEntry(path: try Self.path("p"), changed: 1, item: .folder))
    let file = try #require(FileEntry(path: try Self.path("p", "a"), changed: 2, item: .file(size: 6, runs: true)))
    return [
      .entry(folder), .entry(file), .data(try #require(FileData(Data("abc".utf8)))),
      .data(try #require(FileData(Data("def".utf8)))),
    ]
  }

  @Test("a block's bytes are whole entries and data, one after another, and read back as written")
  func blockMessages() throws {
    let messages = try Self.held()
    let bytes = FileBlock.bytes(of: messages)
    #expect(bytes == messages.reduce(Data()) { $0 + $1.encoded() })
    #expect(try FileBlock.messages(in: bytes) == messages)
  }

  @Test("a block that holds another kind, half a message, a length past its end or a byte left over can't be read")
  func blockMessagesRefused() throws {
    let messages = try Self.held()
    let inner = FileMessage.block(try #require(FileBlock(method: .lzfse, unpacked: 100, packed: 10)))
    let others: [FileMessage] = [
      .done, .credit(try #require(FileCredit(bytes: 1))), .failed(.cancelled), inner,
      .packed(try #require(FilePacked(Data([1])))),
    ]
    for other in others {
      let bytes = FileBlock.bytes(of: messages + [other])
      #expect(throws: WireError.self) {
        try FileBlock.messages(in: bytes)
      }
    }
    let last = FileBlock.bytes(of: [messages[3]])
    let before = FileBlock.bytes(of: Array(messages.prefix(3)))
    for cut in [1, 4, 5, last.count - 1] {
      #expect(throws: WireError.truncated) {
        try FileBlock.messages(in: before + last.prefix(cut))
      }
    }
    #expect(throws: WireError.self) {
      try FileBlock.messages(in: FileBlock.bytes(of: messages) + Data([0]))
    }
  }
}
