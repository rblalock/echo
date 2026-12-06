import EchoTestSupport
import Foundation
import Security
import Testing

@testable import EchoLink

struct PairedMacsTests {
  private let seal = TestSeal.make()
  private let work = PairedMac(
    name: "work",
    address: "work",
    key: KeyHash(bytes: Data(repeating: 1, count: 32)),
    mayConnectHere: false
  )

  @Test("pairing a Mac again under a new name replaces it, so one key is one Mac")
  func oneMacPerKey() {
    var macs = PairedMacs([work])
    var renamed = work
    renamed.name = "Work Mac"
    macs.remember(renamed)
    #expect(macs.macs == [renamed])
  }

  @Test("a Mac renamed there keeps everything else, and renaming a Mac no longer paired pairs nothing")
  func renamed() {
    var macs = PairedMacs([work])
    macs.rename(work.key, to: "Desk")
    #expect(macs.macs.map(\.name) == ["Desk"])
    #expect(macs.macs.first?.address == work.address)
    var none = PairedMacs()
    none.rename(work.key, to: "Desk")
    #expect(none.macs.isEmpty)
  }

  @Test("pairing the other way keeps what was known: the address this Mac reaches it at, and leave to connect here")
  func keepsWhatWasKnown() {
    var macs = PairedMacs([work])
    macs.remember(PairedMac(name: "work", address: nil, key: work.key, mayConnectHere: true))
    macs.remember(PairedMac(name: "work", address: "work", key: work.key, mayConnectHere: false))
    #expect(macs.macs.first?.address == "work")
    #expect(macs.macs.first?.mayConnectHere == true)
  }

  @Test("opening a Mac that may only watch this one doesn't give it leave to control")
  func openingKeepsWatchOnly() {
    var macs = PairedMacs([
      PairedMac(name: "work", address: nil, key: work.key, mayConnectHere: true, mayControl: false)
    ])
    macs.remember(PairedMac(name: "work", address: "work", key: work.key, mayConnectHere: false, mayControl: true))
    #expect(macs.macs.first?.mayControl == false)
  }

  @Test("a list saved before leave to control existed reads as allowed to control")
  func olderListMayControl() throws {
    let saved = PairedMac(name: "work", address: nil, key: work.key, mayConnectHere: true, mayControl: false)
    let encoder = JSONEncoder()
    let encoded = try encoder.encode(saved)
    var fields = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    fields["mayControl"] = nil
    let older = try JSONSerialization.data(withJSONObject: fields)
    let decoder = JSONDecoder()
    let read = try decoder.decode(PairedMac.self, from: older)
    #expect(read.mayControl)
  }

  @Test("the saved list reads back, and no file reads as no Macs")
  func file() throws {
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    #expect(try PairedMacs.load(from: url, seal: seal) == PairedMacs())
    let macs = PairedMacs([work])
    try macs.save(to: url, seal: seal)
    #expect(try PairedMacs.load(from: url, seal: seal) == PairedMacs([work]))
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
    try await store.remember(work)
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
    await #expect(throws: LinkError.pairedMacsUnsaved) {
      try await store.stopOpening(work.key)
    }
    #expect(await store.macs == [work])
  }

  @Test("a list another program wrote, or changed, isn't trusted: it is set aside and the list starts over")
  func unsigned() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "paired.json")
    let other = PairedMacs([work])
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
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let withWork = PairedMacs([work])
    try withWork.save(to: url, seal: seal)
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
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let fresh = TestSeal.make()
    let encoder = JSONEncoder()
    let list = try encoder.encode(PairedMacs([work]))
    let old = try encoder.encode(UnnumberedList(list: list, seal: try #require(fresh.sign(list))))
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try old.write(to: url)
    #expect(try PairedMacs.load(from: url, seal: fresh) == PairedMacs([work]))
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
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let saved = PairedMacs([work])
    try saved.save(to: url, seal: working)
    #expect(try PairedMacs.load(from: url, seal: unreadable) == saved)
    let emptied = PairedMacs()
    #expect(throws: LinkError.pairedMacsUnsaved) {
      try emptied.save(to: url, seal: unreadable)
    }
  }

  @Test("a Mac forgotten in another running copy is neither let in nor written back by this one")
  func anotherCopy() async throws {
    let file = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
      .appending(path: "paired.json")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let home = PairedMac(
      name: "home",
      address: "home",
      key: KeyHash(bytes: Data(repeating: 2, count: 32)),
      mayConnectHere: true
    )
    let forgetting = PairedMacsStore(file: file, seal: seal)
    try await forgetting.remember(PairedMac(name: "work", address: "work", key: work.key, mayConnectHere: true))
    let reading = PairedMacsStore(file: file, seal: seal)
    let changing = PairedMacsStore(file: file, seal: seal)
    try await forgetting.stopAllowing(work.key)
    #expect(await reading.mac(with: work.key)?.mayConnectHere == false)
    try await changing.remember(home)
    let reread = PairedMacsStore(file: file, seal: seal)
    #expect(await reread.mac(with: work.key)?.mayConnectHere == false)
    #expect(await reread.mac(with: home.key) != nil)
  }

  @Test("forgetting one direction of a two-way pair keeps the other; a Mac with nothing left goes")
  func oneDirection() {
    let key = KeyHash(bytes: Data(repeating: 7, count: 32))
    var list = PairedMacs([PairedMac(name: "work", address: "work.ts.net", key: key, mayConnectHere: true)])
    list.stopAllowing(key)
    #expect(list.macs.first?.address == "work.ts.net")
    #expect(list.macs.first?.mayConnectHere == false)
    list.stopOpening(key)
    #expect(list.macs.isEmpty)
    var visitor = PairedMacs([PairedMac(name: "Home", address: "home.ts.net", key: key, mayConnectHere: true)])
    visitor.stopOpening(key)
    #expect(visitor.macs.first?.address == nil)
    #expect(visitor.macs.first?.mayConnectHere == true)
  }

  @Test("an address belongs to one Mac: remembering another there takes it from the first")
  func oneMacPerAddress() {
    let first = KeyHash(bytes: Data(repeating: 7, count: 32))
    let second = KeyHash(bytes: Data(repeating: 8, count: 32))
    var list = PairedMacs([
      PairedMac(name: "old", address: "work.local", key: first, mayConnectHere: true)
    ])
    list.remember(PairedMac(name: "new", address: "work.local", key: second, mayConnectHere: false))
    #expect(list.macs.first { $0.key == first }?.address == nil)
    #expect(list.macs.first { $0.key == first }?.mayConnectHere == true)
    #expect(list.macs.first { $0.key == second }?.address == "work.local")
  }
}
