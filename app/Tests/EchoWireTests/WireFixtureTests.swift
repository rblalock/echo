import EchoWire
import Foundation
import Testing

struct WireFixtureTests {
  // Written from the wire's description alone, by a second encoder, so the Swift one is checked against it.
  private static func folder() throws -> URL {
    try #require(Bundle.module.resourceURL)
      .appending(path: "Fixtures/v2")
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
