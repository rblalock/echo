import EchoLink
import EchoWire
import Testing

struct FileIntakeTests {
  private static func offer(items: UInt32 = 10, bytes: UInt64 = 100) throws -> FileOffer {
    try #require(FileOffer(purpose: .dropped, items: items, bytes: bytes, name: "x"))
  }

  private static func entry(_ path: [String], _ item: FileItem) throws -> FileEntry {
    let place = try #require(WirePath(path))
    return try #require(FileEntry(path: place, changed: 0, item: item))
  }

  private static func link(_ path: [String], up: UInt8, to target: [String]) throws -> FileEntry {
    try entry(path, .link(up: up, path: try #require(WirePath(target))))
  }

  private static func folder(_ path: String...) throws -> FileEntry {
    try entry(path, .folder)
  }

  private static func file(_ path: String..., size: UInt64 = 0) throws -> FileEntry {
    try entry(path, .file(size: size, runs: false))
  }

  @Test("data past a file's size is a bad entry")
  func pastSize() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.file("a", size: 4)) == nil)
    #expect(intake.take(data: 3) == nil)
    #expect(intake.take(data: 2) == .badEntry)
  }

  @Test("an entry whose folder hasn't come is a bad entry")
  func noFolder() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.file("p", "a")) == .badEntry)
  }

  @Test("a second entry at one place is a bad entry, though its name differs in case or in how an accent is composed")
  func samePlace() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.folder("p")) == nil)
    #expect(intake.take(try Self.file("p", "Caf\u{E9}")) == nil)
    #expect(intake.take(try Self.file("p", "cafe\u{301}")) == .badEntry)
    #expect(intake.take(try Self.folder("P")) == .badEntry)
  }

  @Test("an entry under a link is a bad entry")
  func underLink() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.folder("p")) == nil)
    #expect(intake.take(try Self.link(["p", "l"], up: 0, to: ["x"])) == nil)
    #expect(intake.take(try Self.file("p", "l", "a")) == .badEntry)
  }

  @Test("more items or bytes than offered is a bad entry")
  func pastOffer() throws {
    var items = FileIntake(try Self.offer(items: 1))
    #expect(items.take(try Self.file("a")) == nil)
    #expect(items.take(try Self.file("b")) == .badEntry)
    var bytes = FileIntake(try Self.offer(bytes: 5))
    #expect(bytes.take(try Self.file("a", size: 6)) == .badEntry)
  }

  @Test("a link to something that didn't come with the transfer is a bad entry at done")
  func linkOutside() throws {
    var intake = FileIntake(try Self.offer(items: 2, bytes: 0))
    #expect(intake.take(try Self.folder("p")) == nil)
    #expect(intake.take(try Self.link(["p", "l"], up: 1, to: ["Documents"])) == nil)
    #expect(intake.done() == .badEntry)
  }

  @Test("a link is written as steps up and the path down, and done holds once everything offered came")
  func linkTarget() throws {
    var intake = FileIntake(try Self.offer(items: 4, bytes: 2))
    #expect(intake.take(try Self.folder("p")) == nil)
    #expect(intake.take(try Self.folder("p", "lib")) == nil)
    #expect(intake.take(try Self.file("p", "x", size: 2)) == nil)
    #expect(intake.done() == .badEntry)
    #expect(intake.take(data: 2) == nil)
    #expect(intake.take(try Self.link(["p", "lib", "l"], up: 1, to: ["x"])) == nil)
    #expect(intake.links.map(\.target) == ["../x"])
    #expect(intake.done() == nil)
    #expect(intake.roots == ["p"])
  }
}
