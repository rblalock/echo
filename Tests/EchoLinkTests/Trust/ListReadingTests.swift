import EchoTestSupport
import Foundation
import Security
import Testing

@testable import EchoLink

struct ListReadingTests {
  private let work = PairedMacs([
    PairedMac(name: "work", address: "work", key: KeyHash(bytes: Data(repeating: 1, count: 32)), mayConnectHere: true)
  ])

  @Test("a list another key signed, or bytes that aren't a list, aren't trusted")
  func unsigned() throws {
    let seal = TestSeal.make()
    let other = try sealed(work, by: TestSeal.make())
    #expect(ListReading(sealed: other, seal: seal, latest: 0) == .refused)
    #expect(ListReading(sealed: Data("{".utf8), seal: seal, latest: 0) == .refused)
  }

  @Test("a list older than the newest saved, as one from before a Mac was forgotten, isn't trusted")
  func rolledBack() throws {
    let seal = TestSeal.make()
    let before = try sealed(work, by: seal)
    let latest = try PairedMacs()
      .save(to: .unsaved(), seal: seal, after: seal.latest ?? 0)
    #expect(ListReading(sealed: before, seal: seal, latest: latest) == .refused)
    #expect(ListReading(sealed: before, seal: seal, latest: latest - 1) == .trusted(work, serial: latest - 1))
  }

  @Test("the Keychain's answer reads as its list, no list, or one it couldn't give now")
  func keychain() throws {
    let seal = TestSeal.make()
    let data = try sealed(work, by: seal)
    #expect(ListReading(.found(data), seal: seal, latest: 1) == .trusted(work, serial: 1))
    #expect(ListReading(.absent, seal: seal, latest: 1) == .absent)
    #expect(ListReading(.unreadable, seal: seal, latest: 1) == .unknown)
  }

  private func sealed(_ macs: PairedMacs, by seal: Seal) throws -> Data {
    let keeping = ListKeeping.unsaved()
    try macs.save(to: keeping, seal: seal, after: seal.latest ?? 0)
    guard case .found(let data) = keeping.read() else {
      throw LinkError.pairedMacsUnsaved
    }
    return data
  }
}
