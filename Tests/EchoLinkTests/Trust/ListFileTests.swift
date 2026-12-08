import EchoTestSupport
import Foundation
import Testing

@testable import EchoLink

struct ListFileTests {
  private let work = PairedMacs([
    PairedMac(name: "work", address: "work", key: KeyHash(bytes: Data(repeating: 1, count: 32)), mayConnectHere: true)
  ])

  @Test("no file is no list")
  func absent() {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let reading = ListFile(url)
      .read(seal: TestSeal.make(), latest: 0)
    #expect(reading == .absent)
  }

  @Test("a file that isn't a list isn't trusted")
  func notAList() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try Data("{".utf8)
      .write(to: url)
    let reading = ListFile(url)
      .read(seal: TestSeal.make(), latest: 0)
    #expect(reading == .refused)
  }

  @Test("a file that is there but can't be read now is unknown, not damaged")
  func unreadable() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    let reading = ListFile(url)
      .read(seal: TestSeal.make(), latest: 0)
    #expect(reading == .unknown)
  }

  @Test("a copy written where Echo's folder was moved away makes the folder again")
  func writesFolder() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let seal = TestSeal.make()
    let kept = ListKeeping.unsaved()
    let file = ListFile(folder.appending(path: "paired-macs.json"))
    let serial = try work.save(to: kept, copyingTo: file, seal: seal, after: seal.latest ?? 0)
    #expect(file.read(seal: seal, latest: serial) == .trusted(work, serial: serial))
  }

  @Test("a list saved before lists had serials is trusted only while no serial is recorded")
  func unnumbered() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let seal = TestSeal.make()
    let encoder = JSONEncoder()
    let list = try encoder.encode(work)
    try encoder.encode(UnnumberedList(list: list, seal: try #require(seal.sign(list))))
      .write(to: url)
    let file = ListFile(url)
    #expect(file.read(seal: seal, latest: 0) == .trusted(work, serial: 0))
    #expect(file.read(seal: seal, latest: 1) == .refused)
  }
}
