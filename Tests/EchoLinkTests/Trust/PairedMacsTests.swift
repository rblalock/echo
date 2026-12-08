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

  @Test("while the Keychain can't say the newest serial, nothing is saved, so no older serial is written over it")
  func unknownSerial() throws {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
    let unreadable = try #require(Seal(privateKey: key, counter: SealCounter(read: { nil }, write: { _ in })))
    let keeping = ListKeeping.unsaved()
    #expect(throws: LinkError.pairedMacsUnsaved) {
      try PairedMacs([work])
        .save(to: keeping, seal: unreadable, after: unreadable.latest ?? 0)
    }
    #expect(keeping.read() == .absent)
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
