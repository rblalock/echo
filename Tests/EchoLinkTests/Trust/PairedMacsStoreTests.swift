import EchoTestSupport
import Foundation
import Synchronization
import Testing

@testable import EchoLink

struct PairedMacsStoreTests {
  private let seal = TestSeal.make()
  private let work = PairedMac(
    name: "work",
    address: "work",
    key: KeyHash(bytes: Data(repeating: 1, count: 32)),
    mayConnectHere: true
  )
  private let home = PairedMac(
    name: "home",
    address: "home",
    key: KeyHash(bytes: Data(repeating: 2, count: 32)),
    mayConnectHere: true
  )

  @Test("a list gone though one was saved starts with no Macs and says so at each launch until a Mac is paired")
  func missing() async throws {
    try await PairedMacsStore(keeping: .unsaved(), seal: seal)
      .remember(work)
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal)
    #expect(store.loss == .missing)
    #expect(await store.macs.isEmpty)
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == .missing)
    try await store.remember(home)
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == nil)
  }

  @Test("a list kept only in the file moves into the Keychain, and outlives Echo's folder, which gets its copy back")
  func moves() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    try fileCopy(at: file, holding: PairedMacs([work]))
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(store.loss == nil)
    #expect(await store.macs == [work])
    #expect(keeping.read() != .absent)
    try FileManager.default.removeItem(at: folder)
    let again = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(again.loss == nil)
    #expect(await again.macs == [work])
    let copy = ListFile(file)
      .read(seal: seal, latest: try #require(seal.latest))
    #expect(copy.trusted?.macs == PairedMacs([work]))
  }

  @Test("a change an older Echo saves only to the file is the list, in this copy and at the next launch")
  func olderEcho() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    try await store.remember(work)
    try fileCopy(at: file, holding: PairedMacs([work, home]))
    #expect(await store.macs == [work, home])
    let next = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(next.loss == nil)
    #expect(await next.macs == [work, home])
  }

  @Test("a lost list the person has heard about is let go, so later launches stop saying it")
  func acceptLoss() async throws {
    try PairedMacs([work])
      .save(to: .unsaved(), seal: seal)
    let keeping = ListKeeping.unsaved()
    await PairedMacsStore(keeping: keeping, seal: seal)
      .acceptLoss()
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == nil)
  }

  @Test("letting a lost list go never wipes a list another copy of Echo saved since")
  func acceptLossAfterSave() async throws {
    try PairedMacs([work])
      .save(to: .unsaved(), seal: seal)
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal)
    try PairedMacs([home])
      .save(to: keeping, seal: seal)
    await store.acceptLoss()
    #expect(await PairedMacsStore(keeping: keeping, seal: seal).macs == [home])
  }

  @Test("a file another key signed, with no list in the Keychain, is a lost list, and stays as it was until a change")
  func altered() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired.json")
    try fileCopy(at: file, holding: PairedMacs([work]), by: TestSeal.make())
    let written = try Data(contentsOf: file)
    let store = PairedMacsStore(keeping: .unsaved(), seal: seal, file: file)
    #expect(store.loss == .damaged)
    #expect(await store.macs.isEmpty)
    #expect(try Data(contentsOf: file) == written)
  }

  @Test("a file put back from before a Mac was forgotten never lets it in, and gets the newer list back")
  func rolledBack() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    try await store.remember(work)
    let before = try Data(contentsOf: file)
    try await store.stopAllowing(work.key)
    try before.write(to: file)
    let next = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(next.loss == nil)
    #expect(await next.mac(with: work.key)?.mayConnectHere == false)
    let copy = ListFile(file)
      .read(seal: seal, latest: try #require(seal.latest))
    #expect(copy.trusted?.macs.macs.first?.mayConnectHere == false)
  }

  @Test("a list saved before lists had serials moves with a serial, and can't stand in for a newer one after")
  func unnumbered() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    let encoder = JSONEncoder()
    let list = try encoder.encode(PairedMacs([work]))
    let old = try encoder.encode(UnnumberedList(list: list, seal: try #require(seal.sign(list))))
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try old.write(to: file)
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(await store.macs == [work])
    #expect(seal.latest == 1)
    try await store.stopOpening(work.key)
    try old.write(to: file)
    let next = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(await next.mac(with: work.key)?.address == nil)
  }

  @Test("a list the Keychain can't take stays in its file, and is still the list")
  func keychainRefuses() async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try fileCopy(at: file, holding: PairedMacs([work]))
    let refusing = ListKeeping(read: { .absent }, write: { _ throws(LinkError) in throw .pairedMacsUnsaved })
    let store = PairedMacsStore(keeping: refusing, seal: seal, file: file)
    #expect(store.loss == nil)
    #expect(await store.macs == [work])
    #expect(FileManager.default.fileExists(atPath: file.path))
  }

  @Test("while the Keychain can't answer at launch nothing is given up, and once it answers, saves go on")
  func keychainUnknown() async throws {
    let answers = Mutex(false)
    let kept = ListKeeping.unsaved()
    let waking = ListKeeping(read: { answers.withLock { $0 } ? kept.read() : .unreadable }, write: kept.write)
    let store = PairedMacsStore(keeping: waking, seal: seal)
    #expect(store.loss == nil)
    answers.withLock { $0 = true }
    try await store.remember(home)
    #expect(await store.macs == [home])
  }

  @Test("a list found lost once the Keychain answers is never written over, so the next launch says it")
  func lostWhileUnknown() async throws {
    try PairedMacs([work])
      .save(to: .unsaved(), seal: seal)
    let answers = Mutex(false)
    let kept = ListKeeping.unsaved()
    let waking = ListKeeping(read: { answers.withLock { $0 } ? kept.read() : .unreadable }, write: kept.write)
    let store = PairedMacsStore(keeping: waking, seal: seal)
    #expect(store.loss == nil)
    answers.withLock { $0 = true }
    await #expect(throws: LinkError.pairedMacsUnsaved) {
      try await store.remember(home)
    }
    #expect(PairedMacsStore(keeping: kept, seal: seal).loss == .missing)
  }

  @Test("a change that can't be saved leaves the list as it was")
  func unsaved() async throws {
    let kept = ListKeeping.unsaved()
    let full = Mutex(false)
    let filling = ListKeeping(
      read: kept.read,
      write: { data throws(LinkError) in
        guard !full.withLock({ $0 }) else {
          throw .pairedMacsUnsaved
        }
        try kept.write(data)
      }
    )
    let store = PairedMacsStore(keeping: filling, seal: seal)
    try await store.remember(work)
    full.withLock { $0 = true }
    await #expect(throws: LinkError.pairedMacsUnsaved) {
      try await store.stopOpening(work.key)
    }
    #expect(await store.macs == [work])
  }

  @Test("a Mac forgotten in another running copy is neither let in nor written back by this one")
  func anotherCopy() async throws {
    let keeping = ListKeeping.unsaved()
    let forgetting = PairedMacsStore(keeping: keeping, seal: seal)
    try await forgetting.remember(work)
    let reading = PairedMacsStore(keeping: keeping, seal: seal)
    let changing = PairedMacsStore(keeping: keeping, seal: seal)
    try await forgetting.stopAllowing(work.key)
    #expect(await reading.mac(with: work.key)?.mayConnectHere == false)
    try await changing.remember(home)
    let reread = PairedMacsStore(keeping: keeping, seal: seal)
    #expect(await reread.mac(with: work.key)?.mayConnectHere == false)
    #expect(await reread.mac(with: home.key) != nil)
  }

  @Test("a list another copy saves while this one opens is read at the next ask, never taken for older")
  func savedWhileOpening() async throws {
    let kept = ListKeeping.unsaved()
    try await PairedMacsStore(keeping: kept, seal: seal)
      .remember(work)
    let first = Mutex(true)
    // The other copy saves just after this one reads the list, so the list read is older than the serial after it.
    let racing = ListKeeping(
      read: {
        let read = kept.read()
        if first.withLock({ $0 }) {
          first.withLock { $0 = false }
          _ = try? PairedMacs([work, home])
            .save(to: kept, seal: seal)
        }
        return read
      },
      write: kept.write
    )
    let store = PairedMacsStore(keeping: racing, seal: seal)
    #expect(store.loss == nil)
    #expect(await store.macs == [work, home])
  }

  // Saves `macs` to the file alone, as an older Echo does.
  private func fileCopy(at url: URL, holding macs: PairedMacs, by signer: Seal? = nil) throws {
    try macs.save(to: .unsaved(), copyingTo: ListFile(url), seal: signer ?? seal)
  }
}
