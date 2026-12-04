import EchoWire
import Foundation
import Testing

struct WireFixtureTests {
  // Written from the wire's description alone, by a second encoder, so the Swift one is checked against it.
  private static func folder(_ version: String = "v3") throws -> URL {
    try #require(Bundle.module.resourceURL)
      .appending(path: "Fixtures/\(version)")
  }

  // Version 2's hello and welcome, as its Macs still send them: only these two of its messages are kept.
  @Test(
    "a hello and a welcome from a version 2 Mac read as another version, so either Mac can say which to update",
    arguments: ["control-hello", "control-welcome"]
  )
  func versionTwo(_ name: String) throws {
    let folder = try Self.folder("v2")
    let bytes = try Data(contentsOf: folder.appending(path: "\(name).bin"))
    let (_, kind) = try Framing.header(bytes.prefix(Framing.headerSize), on: .control)
    #expect(throws: WireError.otherVersion(2)) {
      try ControlMessage.decode(kind: kind, body: bytes.dropFirst(Framing.headerSize))
    }
  }

  @Test("every message is exactly its fixture's bytes and reads back from them", arguments: Sample.all)
  func fixture(_ sample: Sample) throws {
    let folder = try Self.folder()
    let bytes = try Data(contentsOf: folder.appending(path: "\(sample.name).bin"))
    #expect(try sample.encoded() == bytes)
    let (length, kind) = try Framing.header(bytes.prefix(Framing.headerSize), on: sample.lane)
    #expect(length == bytes.count - Framing.headerSize)
    #expect(try sample.readsBack(kind, bytes.dropFirst(Framing.headerSize)))
  }

  @Test("every fixture on disk has a sample, so none is left untested")
  func everyFixture() throws {
    let folder = try Self.folder()
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
      .filter { $0.hasSuffix(".bin") }
      .map { String($0.dropLast(4)) }
    #expect(Set(names) == Set(Sample.all.map(\.name)))
  }
}
