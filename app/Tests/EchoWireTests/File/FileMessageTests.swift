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

  @Test("an offer of no items, or of more than a hundred thousand, can't be made or read")
  func offerItems() throws {
    #expect(FileOffer(purpose: .dropped, items: 0, bytes: 0, name: "a") == nil)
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
    #expect(throws: WireError.unknownKind(9)) {
      try FileMessage.decode(kind: 9, body: Data())
    }
  }
}
