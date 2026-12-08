import EchoTestSupport
import Foundation
import Security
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

  @Test("a list gone though one was saved starts with no Macs, and says it was lost")
  func missing() async throws {
    try await PairedMacsStore(keeping: .unsaved(), seal: seal)
      .remember(work)
    let store = PairedMacsStore(keeping: .unsaved(), seal: seal)
    #expect(store.loss == .missing)
    #expect(await store.macs.isEmpty)
  }

  @Test("a lost list is said at each launch until a Mac is paired")
  func missingUntilPaired() async throws {
    try await PairedMacsStore(keeping: .unsaved(), seal: seal)
      .remember(work)
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal)
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == .missing)
    try await store.remember(home)
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == nil)
  }

  @Test("a list kept only in the file moves into the Keychain")
  func moves() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    try fileCopy(at: file, holding: PairedMacs([work]))
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(store.loss == nil)
    #expect(await store.macs == [work])
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == nil)
  }

  @Test("a list in the Keychain outlives Echo's folder, which gets its copy back")
  func outlivesFolder() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    let keeping = ListKeeping.unsaved()
    try await PairedMacsStore(keeping: keeping, seal: seal, file: file)
      .remember(work)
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
      .save(to: .unsaved(), seal: seal, after: seal.latest ?? 0)
    let keeping = ListKeeping.unsaved()
    await PairedMacsStore(keeping: keeping, seal: seal)
      .acceptLoss()
    #expect(PairedMacsStore(keeping: keeping, seal: seal).loss == nil)
  }

  @Test("letting a lost list go never wipes a list another copy of Echo saved since")
  func acceptLossAfterSave() async throws {
    try PairedMacs([work])
      .save(to: .unsaved(), seal: seal, after: seal.latest ?? 0)
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal)
    try PairedMacs([home])
      .save(to: keeping, seal: seal, after: seal.latest ?? 0)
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
      .save(to: .unsaved(), seal: seal, after: seal.latest ?? 0)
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

  @Test("changes two running copies of Echo save at the same moment all stand, as each waits its turn on the lock")
  func sameMoment() async throws {
    let lock = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: lock) }
    let keeping = ListKeeping.unsaved()
    let copies = [
      PairedMacsStore(keeping: keeping, seal: seal, lock: ListLock(lock)),
      PairedMacsStore(keeping: keeping, seal: seal, lock: ListLock(lock)),
    ]
    let count = 40
    try await withThrowingTaskGroup(of: Void.self) { group in
      for index in 0..<count {
        group.addTask {
          try await copies[index % copies.count].remember(Self.mac(index))
        }
      }
      try await group.waitForAll()
    }
    #expect(await PairedMacsStore(keeping: keeping, seal: seal).macs.count == count)
  }

  @Test("a file copy that couldn't be written while the Keychain kept the list gets it at the next launch")
  func fileHeals() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    // A folder Echo can't write in, so the copy can't be written there.
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    let file = folder.appending(path: "paired-macs.json")
    let keeping = ListKeeping.unsaved()
    try await PairedMacsStore(keeping: keeping, seal: seal, file: file)
      .remember(work)
    #expect(!FileManager.default.fileExists(atPath: file.path))
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    _ = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    let copy = ListFile(file)
      .read(seal: seal, latest: try #require(seal.latest))
    #expect(copy.trusted?.macs == PairedMacs([work]))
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
            .save(to: kept, seal: seal, after: seal.latest ?? 0)
        }
        return read
      },
      write: kept.write
    )
    let store = PairedMacsStore(keeping: racing, seal: seal)
    #expect(store.loss == nil)
    #expect(await store.macs == [work, home])
  }

  @Test("a serial that can't be read as a change is made refuses it, so the list kept is never saved over unread")
  func serialUnknown() async throws {
    let unanswered = Mutex(0)
    let seal = try Self.seal { serial in
      unanswered.withLock { count in
        guard count > 0 else {
          return serial
        }
        count -= 1
        return nil
      }
    }
    let kept = ListKeeping.unsaved()
    try PairedMacs([work])
      .save(to: kept, seal: seal, after: seal.latest ?? 0)
    // Unread at launch and as the change reads the list; read again as it would be saved.
    unanswered.withLock { $0 = 2 }
    let store = PairedMacsStore(keeping: kept, seal: seal)
    await #expect(throws: LinkError.pairedMacsUnsaved) {
      try await store.remember(home)
    }
    #expect(await PairedMacsStore(keeping: kept, seal: seal).macs == [work])
  }

  @Test("a serial that couldn't be recorded is never saved under twice, so a file put back can't undo a forget")
  func serialUnrecorded() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "paired-macs.json")
    let seal = try Self.seal(keeping: false) { $0 }
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    try await store.remember(work)
    let allowed = try Data(contentsOf: file)
    try await store.stopAllowing(work.key)
    try allowed.write(to: file)
    let next = PairedMacsStore(keeping: keeping, seal: seal, file: file)
    #expect(await next.mac(with: work.key)?.mayConnectHere == false)
  }

  @Test(
    "a change while another copy of Echo never lets go of the lock is refused a moment on, and nothing is written",
    .timeLimit(.minutes(1))
  )
  func lockHeld() async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    #expect(FileManager.default.createFile(atPath: url.path, contents: nil))
    let holder = try FileHandle(forUpdating: url)
    defer { try? holder.close() }
    #expect(flock(holder.fileDescriptor, LOCK_EX) == 0)
    let keeping = ListKeeping.unsaved()
    let store = PairedMacsStore(keeping: keeping, seal: seal, lock: ListLock(url, patience: .milliseconds(50)))
    await #expect(throws: LinkError.pairedMacsUnsaved) {
      try await store.remember(work)
    }
    #expect(keeping.read() == .absent)
  }

  @Test("the list is still read while another copy of Echo holds the lock")
  func lockHeldReads() async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let keeping = ListKeeping.unsaved()
    try await PairedMacsStore(keeping: keeping, seal: seal)
      .remember(work)
    #expect(FileManager.default.createFile(atPath: url.path, contents: nil))
    let holder = try FileHandle(forUpdating: url)
    defer { try? holder.close() }
    #expect(flock(holder.fileDescriptor, LOCK_EX) == 0)
    let store = PairedMacsStore(keeping: keeping, seal: seal, lock: ListLock(url, patience: .milliseconds(50)))
    #expect(await store.macs == [work])
  }

  // A seal whose serial, starting at zero, reads as `read` says, and is recorded only while `keeping`.
  private static func seal(
    keeping: Bool = true,
    reading read: @escaping @Sendable (UInt64) -> UInt64?
  ) throws -> Seal {
    let value = Mutex<UInt64>(0)
    let counter = SealCounter(
      read: { read(value.withLock { $0 }) },
      write: { serial in
        if keeping {
          value.withLock { $0 = serial }
        }
      }
    )
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
    return try #require(Seal(privateKey: key, counter: counter))
  }

  private static func mac(_ index: Int) -> PairedMac {
    PairedMac(
      name: "mac \(index)",
      address: "mac-\(index)",
      key: KeyHash(bytes: Data(repeating: UInt8(index), count: 32)),
      mayConnectHere: true
    )
  }

  // Saves `macs` to the file alone, as an older Echo does.
  private func fileCopy(at url: URL, holding macs: PairedMacs, by signer: Seal? = nil) throws {
    let signer = signer ?? seal
    try macs.save(to: .unsaved(), copyingTo: ListFile(url), seal: signer, after: signer.latest ?? 0)
  }
}
