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

  // Takes a chain of folders this deep, then files in the deepest, as many as fill the count; the least of a few
  // runs, so a busy moment doesn't count.
  private static func timed(depth: Int, entries: Int) throws -> Duration {
    // Long names with accents, which cost the most to normalize.
    let name = String(repeating: "dossiér", count: 6)
    let levels = 1...depth
    let folders = try levels.map { level in try entry(Array(repeating: name, count: level), .folder) }
    let indices = 0..<(entries - depth)
    let files = try indices.map { index in
      try entry(Array(repeating: name, count: depth - 1) + ["\(index)"], .file(size: 0, runs: false))
    }
    var least = Duration.seconds(1_000)
    for _ in 0..<5 {
      var intake = FileIntake(try offer(items: UInt32(entries)))
      let began = ContinuousClock.now
      for entry in folders + files {
        _ = intake.take(entry)
      }
      least = min(least, .now - began)
    }
    return least
  }

  @Test("an entry costs work in proportion to its path, not to its depth squared")
  func deepPaths() throws {
    // A path 4 times as deep costs about 4 times as much to read (measured 4.1×); looking up each folder above it cost
    // 12.3×.
    let shallow = try Self.timed(depth: 8, entries: 600)
    let deep = try Self.timed(depth: 32, entries: 600)
    #expect(deep / shallow < 8)
  }

  @Test("a transfer cut inside a file holds that file's place and the bytes taken, and one cut between items the next")
  func held() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.held == (0, 0))
    #expect(intake.take(try Self.folder("p")) == nil)
    #expect(intake.held == (1, 0))
    #expect(intake.take(try Self.file("p", "a", size: 10)) == nil)
    #expect(intake.held == (1, 0))
    #expect(intake.take(data: 4) == nil)
    #expect(intake.held == (1, 4))
    #expect(intake.take(data: 6) == nil)
    #expect(intake.held == (2, 0))
  }

  @Test("the sender goes on from the offset held or from the start of the item, and nowhere else")
  func resumeWhere() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.file("a", size: 10)) == nil)
    #expect(intake.take(data: 4) == nil)
    for wrong: UInt64 in [3, 5] {
      var tried = intake
      #expect(tried.resume(from: wrong) == .badEntry)
    }
    var again = intake
    #expect(again.resume(from: 0) == nil)
    #expect(again.held == (0, 0))
    #expect(intake.resume(from: 4) == nil)
    #expect(intake.held == (0, 4))
  }

  @Test("the file held must come again, the same, before its bytes")
  func entryAgain() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.file("a", size: 10)) == nil)
    #expect(intake.take(data: 4) == nil)
    #expect(intake.resume(from: 4) == nil)
    var early = intake
    #expect(early.take(data: 1) == .badEntry)
    for other in [
      try Self.file("b", size: 10), try Self.file("a", size: 11), try Self.entry(["a"], .file(size: 10, runs: true)),
    ] {
      var tried = intake
      #expect(tried.take(other) == .badEntry)
    }
    #expect(intake.take(try Self.file("a", size: 10)) == nil)
    #expect(intake.take(data: 6) == nil)
    #expect(intake.held == (1, 0))
  }

  @Test("a file taken up takes no more bytes than were left of it")
  func resumedSize() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.file("a", size: 10)) == nil)
    #expect(intake.take(data: 4) == nil)
    #expect(intake.resume(from: 4) == nil)
    #expect(intake.take(try Self.file("a", size: 10)) == nil)
    #expect(intake.take(data: 7) == .badEntry)
  }

  @Test("a transfer cut between items goes on with a new entry, from no offset but 0")
  func resumeBetween() throws {
    var intake = FileIntake(try Self.offer())
    #expect(intake.take(try Self.file("a", size: 2)) == nil)
    #expect(intake.take(data: 2) == nil)
    var past = intake
    #expect(past.resume(from: 1) == .badEntry)
    #expect(intake.resume(from: 0) == nil)
    #expect(intake.take(try Self.file("a", size: 2)) == .badEntry)
    #expect(intake.take(try Self.file("b", size: 2)) == nil)
  }
}
