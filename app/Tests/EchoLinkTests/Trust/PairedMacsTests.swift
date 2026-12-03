import EchoTestSupport
import Foundation
import Security
import Testing

@testable import EchoLink

struct PairedMacsTests {
  private let seal = TestSeal.make()
  private let isswork = PairedMac(
    name: "isswork",
    address: "isswork",
    key: KeyHash(bytes: Data(repeating: 1, count: 32)),
    mayConnectHere: false
  )

  @Test("pairing a Mac again under a new name replaces it, so one key is one Mac")
  func oneMacPerKey() {
    var macs = PairedMacs([isswork])
    var renamed = isswork
    renamed.name = "Work Mac"
    macs.remember(renamed)
    #expect(macs.macs == [renamed])
  }

  @Test("pairing the other way keeps what was known: the address this Mac reaches it at, and leave to connect here")
  func keepsWhatWasKnown() {
    var macs = PairedMacs([isswork])
    macs.remember(PairedMac(name: "isswork", address: nil, key: isswork.key, mayConnectHere: true))
    macs.remember(PairedMac(name: "isswork", address: "isswork", key: isswork.key, mayConnectHere: false))
    #expect(macs.macs.first?.address == "isswork")
    #expect(macs.macs.first?.mayConnectHere == true)
  }

  @Test("the saved list reads back, and no file reads as no Macs")
  func file() throws {
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    #expect(try PairedMacs.load(from: url, seal: seal) == PairedMacs())
    let macs = PairedMacs([isswork])
    try macs.save(to: url, seal: seal)
    #expect(try PairedMacs.load(from: url, seal: seal) == PairedMacs([isswork]))
  }

  @Test("a damaged file is set aside and the list starts over, so Echo keeps working")
  func damaged() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: "paired.json")
    try Data("{".utf8)
      .write(to: url)
    let store = PairedMacsStore(file: url, seal: seal)
    #expect(store.startedOver)
    #expect(await store.macs.isEmpty)
    #expect(FileManager.default.fileExists(atPath: folder.appending(path: "paired.damaged.json").path))
  }

  @Test("a change that can't be saved leaves the list as it was")
  func unsaved() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let store = PairedMacsStore(file: folder.appending(path: "paired.json"), seal: seal)
    try await store.remember(isswork)
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
    await #expect(throws: LinkError.pairedMacsUnsaved) {
      try await store.stopOpening(isswork.key)
    }
    #expect(await store.macs == [isswork])
  }

  @Test("a list another program wrote, or changed, isn't trusted: it is set aside and the list starts over")
  func unsigned() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let url = folder.appending(path: "paired.json")
    let other = PairedMacs([isswork])
    try other.save(to: url, seal: TestSeal.make())
    #expect(throws: LinkError.pairedMacsUnreadable) {
      try PairedMacs.load(from: url, seal: seal)
    }
    let store = PairedMacsStore(file: url, seal: seal)
    #expect(store.startedOver)
  }

  @Test("an older copy of the list, such as the one from before a Mac was forgotten, can't be put back")
  func rolledBack() throws {
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
    let withIsswork = PairedMacs([isswork])
    try withIsswork.save(to: url, seal: seal)
    let before = try Data(contentsOf: url)
    let forgotten = PairedMacs()
    try forgotten.save(to: url, seal: seal)
    try before.write(to: url)
    #expect(throws: LinkError.pairedMacsUnreadable) {
      try PairedMacs.load(from: url, seal: seal)
    }
  }

  @Test("a list saved before lists had serials is read once and saved again with one, and can't come back after")
  func unnumbered() throws {
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
    let fresh = TestSeal.make()
    let encoder = JSONEncoder()
    let list = try encoder.encode(PairedMacs([isswork]))
    let old = try encoder.encode(UnnumberedList(list: list, seal: try #require(fresh.sign(list))))
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try old.write(to: url)
    #expect(try PairedMacs.load(from: url, seal: fresh) == PairedMacs([isswork]))
    try old.write(to: url)
    #expect(throws: LinkError.pairedMacsUnreadable) {
      try PairedMacs.load(from: url, seal: fresh)
    }
  }

  @Test("while the Keychain can't say the newest serial, a signed list still loads, and nothing is saved over it")
  func unknownSerial() throws {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
    let working = try #require(Seal(privateKey: key, counter: .unsaved()))
    let unreadable = try #require(Seal(privateKey: key, counter: SealCounter(read: { nil }, write: { _ in })))
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
    let saved = PairedMacs([isswork])
    try saved.save(to: url, seal: working)
    #expect(try PairedMacs.load(from: url, seal: unreadable) == saved)
    let emptied = PairedMacs()
    #expect(throws: LinkError.pairedMacsUnsaved) {
      try emptied.save(to: url, seal: unreadable)
    }
  }

  @Test("forgetting one direction of a two-way pair keeps the other; a Mac with nothing left goes")
  func oneDirection() {
    let key = KeyHash(bytes: Data(repeating: 7, count: 32))
    var list = PairedMacs([PairedMac(name: "isswork", address: "isswork.ts.net", key: key, mayConnectHere: true)])
    list.stopAllowing(key)
    #expect(list.macs.first?.address == "isswork.ts.net")
    #expect(list.macs.first?.mayConnectHere == false)
    list.stopOpening(key)
    #expect(list.macs.isEmpty)
    var visitor = PairedMacs([PairedMac(name: "issBook", address: "issbook.ts.net", key: key, mayConnectHere: true)])
    visitor.stopOpening(key)
    #expect(visitor.macs.first?.address == nil)
    #expect(visitor.macs.first?.mayConnectHere == true)
  }

  @Test("an address belongs to one Mac: remembering another there takes it from the first")
  func oneMacPerAddress() {
    let first = KeyHash(bytes: Data(repeating: 7, count: 32))
    let second = KeyHash(bytes: Data(repeating: 8, count: 32))
    var list = PairedMacs([
      PairedMac(name: "old", address: "isswork.local", key: first, mayConnectHere: true)
    ])
    list.remember(PairedMac(name: "new", address: "isswork.local", key: second, mayConnectHere: false))
    #expect(list.macs.first { $0.key == first }?.address == nil)
    #expect(list.macs.first { $0.key == first }?.mayConnectHere == true)
    #expect(list.macs.first { $0.key == second }?.address == "isswork.local")
  }
}
