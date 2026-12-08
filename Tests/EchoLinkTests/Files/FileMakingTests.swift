import EchoTestSupport
import EchoWire
import Foundation
import Testing

@testable import EchoLink

struct FileMakingTests {
  // Paces far from the rule's edges: one where LZFSE is tried and LZMA, on text, is not, and one over what LZFSE
  // serves.
  private static let lzfsePace = 10_000_000
  private static let fastPace = 200_000_000

  // Makes every step of a walk, the sender taking them as they come.
  private static func steps(
    _ dropped: [String],
    from tree: FileTree,
    at rate: Int = Self.lzfsePace,
    before: () -> Void = {}
  ) async -> [FileStep] {
    let walk = FileWalk(dropped.map { URL(filePath: $0) }, source: tree.source)
    before()
    let ahead = FileAhead()
    async let made: FileMaking.Tally = {
      var maker = ahead.maker()
      var making = FileMaking(walk, source: tree.source, rate: { rate })
      return await making.make(into: &maker)
    }()
    var taker = ahead.taker()
    var steps: [FileStep] = []
    while let step = await taker.next() {
      steps.append(step)
    }
    _ = await made
    return steps
  }

  // What a packed step holds, unpacked.
  private static func messages(in step: FileStep) throws -> [FileMessage] {
    guard case .packed(let block, let bytes, _) = step else {
      return []
    }
    let unpacked = try #require(FilePacking.unpack(bytes, with: block.method, to: block.unpacked))
    return try FileBlock.messages(in: unpacked)
  }

  // The steps as what goes: each entry, and each file's bytes as one run, packed or not.
  private static func parts(of steps: [FileStep]) throws -> [FileStep.Part] {
    var parts: [FileStep.Part] = []
    for step in steps {
      var these: [FileStep.Part] = []
      switch step {
      case .plain(let plain, _):
        these = plain
      case .packed:
        these = try #require(FileStep.parts(of: try messages(in: step)))
      case .from, .unreadable:
        continue
      }
      for part in these {
        FileStep.add(part, to: &parts)
      }
    }
    return parts
  }

  @Test("a folder of small files is packed together, entries and all, in the walk's order")
  func smallFilesTogether() async throws {
    var nodes: [String: FileTree.Node] = ["/d": .folder, "/d/src": .folder]
    for index in 0..<40 {
      nodes["/d/src/file\(index).swift"] = .file(.prose(2_000 + index * 50), runs: false)
    }
    let tree = FileTree(nodes)
    let steps = await Self.steps(["/d/src"], from: tree)
    #expect(steps.count == 1)
    guard case .packed(let block, _, let files) = steps.first else {
      Issue.record("the folder didn't go packed")
      return
    }
    #expect(block.method == .lzfse)
    let walk = FileWalk([URL(filePath: "/d/src")], source: tree.source)
    #expect(files == Int(walk.bytes))
    let entries = try Self.messages(in: steps[0])
      .compactMap { message -> FileEntry? in
        guard case .entry(let entry) = message else {
          return nil
        }
        return entry
      }
    #expect(entries == walk.items.map(\.entry))
  }

  @Test("a file larger than a block is cut at sixteen data messages, and no block is over 1,048,656 bytes")
  func largeFile() async throws {
    let bytes = Data.logLines(3_500_000)
    let tree = FileTree(["/d": .folder, "/d/a.log": .file(bytes, runs: false)])
    let steps = await Self.steps(["/d/a.log"], from: tree)
    #expect(steps.count == 4)
    for (index, step) in steps.enumerated() {
      guard case .packed(let block, _, _) = step else {
        Issue.record("a block of a log went as it is")
        continue
      }
      #expect(block.unpacked <= FileBlock.longest)
      let data = try Self.messages(in: step)
        .compactMap { message -> Int? in
          guard case .data(let data) = message else {
            return nil
          }
          return data.bytes.count
        }
      if index > 0 && index < steps.count - 1 {
        #expect(data == Array(repeating: FileData.longest, count: 16))
      }
    }
    #expect(try Self.parts(of: steps).last == .bytes(bytes))
  }

  @Test("random bytes go as they are, and at a pace over what LZFSE serves nothing is packed")
  func asTheyAre() async throws {
    let noise = Data.noise(2_500_000)
    let log = Data.logLines(1_500_000)
    let tree = FileTree(["/d": .folder, "/d/a.bin": .file(noise, runs: false), "/d/b.log": .file(log, runs: false)])
    for (path, bytes, rate) in [("/d/a.bin", noise, Self.lzfsePace), ("/d/b.log", log, Self.fastPace)] {
      let steps = await Self.steps([path], from: tree, at: rate)
      #expect(
        steps.allSatisfy { step in
          guard case .plain = step else {
            return false
          }
          return true
        }
      )
      #expect(try Self.parts(of: steps).last == .bytes(bytes))
    }
  }

  @Test("a file that ends before its size stops the making, and one that grew is read only to its size")
  func changing() async throws {
    let start = Data.logLines(300_000)
    let shrank = FileTree(["/d": .folder, "/d/a": .file(start, runs: false), "/d/b": .file(start, runs: false)])
    let stopped = await Self.steps(["/d"], from: shrank) {
      shrank.put(.file(start.prefix(1_000), runs: false), at: "/d/a")
    }
    #expect(stopped == [.unreadable(root: "d")])
    let grew = FileTree(["/d": .folder, "/d/a": .file(start, runs: false)])
    let steps = await Self.steps(["/d/a"], from: grew) {
      grew.put(.file(start + start, runs: false), at: "/d/a")
    }
    #expect(try Self.parts(of: steps).last == .bytes(start))
  }

  @Test("an empty file, a folder alone and a link still go")
  func smallItems() async throws {
    let tree = FileTree([
      "/d": .folder, "/d/p": .folder, "/d/p/empty": .file(Data(), runs: false), "/d/p/inner": .folder,
      "/d/p/link": .link("empty"),
    ])
    let steps = await Self.steps(["/d/p"], from: tree)
    let walk = FileWalk([URL(filePath: "/d/p")], source: tree.source)
    #expect(walk.items.count == 4)
    #expect(try Self.parts(of: steps) == walk.items.map { .entry($0.entry) })
  }
}
