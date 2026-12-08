import Foundation

/// The paired Macs, kept signed in the Keychain, with a copy in a file for older builds of Echo. Every change replaces
/// the list whole before it is seen, and is made holding a lock every copy of Echo running as this person takes, on the
/// newest saved list, so a change another copy saved, as during Reopen, is never written over. An older build, which
/// takes no lock, can still save at the same moment as this one; of two saves under one serial, the file's stands.
public actor PairedMacsStore {
  private let copies: ListCopies
  private let lock: ListLock
  private var list: PairedMacs
  // The serial `list` was read or saved under, to tell when another copy of Echo has saved since; nil while the
  // Keychain can't say.
  private var serial: UInt64?
  /// Why the saved list was given up at launch, so the person pairs again; nil when it was read or none was saved.
  public nonisolated let loss: ListLoss?
  // Whether the lost list is still what the copies hold, as no list was saved since.
  private var lossStands: Bool

  /// Reads the list: the newer of the Keychain's and the file's copies that this Mac signed and that is no older than
  /// the newest it saved, which both copies then hold. One gone or untrusted in both, though a list was saved, is
  /// lost: Echo starts with no Macs and says so at each launch, leaving the copies as they are until the first change
  /// is saved. While the Keychain can't say what it holds, Echo goes by no Macs and saves nothing until it can.
  ///
  /// - Parameters:
  ///   - keeping: Where the list is kept.
  ///   - seal: Signs and checks the list.
  ///   - file: Where a copy is kept for older builds of Echo, which read only the file; nil for none.
  ///   - lock: The lock every copy of Echo takes to change the list; none by default, for a list only a test reads.
  public init(keeping: ListKeeping, seal: Seal, file: URL? = nil, lock: ListLock = ListLock(nil)) {
    let copies = ListCopies(keeping: keeping, file: file.map(ListFile.init), seal: seal)
    self.copies = copies
    self.lock = lock
    // A copy behind is repaired only holding the lock; one another copy of Echo holds now is left for the next launch.
    let (latest, choice, repaired) = lock.holdingIfFree { held in
      let (latest, choice) = copies.choose(recording: held)
      guard held, choice.behind, case .list(let macs, let read) = choice.start else {
        return (latest, choice, UInt64?.none)
      }
      return (latest, choice, copies.repair(macs, readAt: read))
    }
    switch choice.start {
    case .list(let macs, let read):
      list = macs
      serial = repaired ?? read
      loss = nil
    case .empty:
      list = PairedMacs()
      serial = latest
      loss = nil
    case .unconfirmed:
      list = PairedMacs()
      serial = nil
      loss = nil
    case .lost(let reason):
      list = PairedMacs()
      serial = latest
      loss = reason
      Log.trust.error("The saved paired list was lost: \(String(describing: reason), privacy: .public)")
    }
    lossStands = loss != nil
  }

  /// Saves an empty list in place of a lost one once the person has heard, so later launches stop saying it. Does
  /// nothing once a list was saved since, by this copy of Echo or another.
  public func acceptLoss() async {
    await lock.holding { held in
      guard held, lossStands, reread(saving: true), lossStands, let serial else {
        return
      }
      do throws(LinkError) {
        self.serial = try copies.save(PairedMacs(), after: serial)
        lossStands = false
      } catch {
        Log.trust.error("The lost paired list couldn't be let go")
      }
    }
  }

  /// The Macs, in the order they were paired.
  public var macs: [PairedMac] {
    get async {
      await refresh()
      return list.macs
    }
  }

  /// The Mac with this key, if it is paired.
  ///
  /// - Parameter key: A key's hash from a connection.
  /// - Returns: The Mac, or nil.
  public func mac(with key: KeyHash) async -> PairedMac? {
    await refresh()
    return list.mac(with: key)
  }

  /// The key paired last at exactly this address, if any.
  ///
  /// - Parameter address: The host name or address a viewer dialled.
  /// - Returns: The key, or nil.
  public func key(at address: String) async -> KeyHash? {
    await refresh()
    return list.macs
      .last { $0.address == address }?
      .key
  }

  /// Adds or updates a Mac and saves the list.
  ///
  /// - Parameter mac: The Mac.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func remember(_ mac: PairedMac) async throws(LinkError) {
    try await change { $0.remember(mac) }
  }

  /// The Mac with this key may no longer open this one without asking; saves the list.
  ///
  /// - Parameter key: Its key's hash.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func stopAllowing(_ key: KeyHash) async throws(LinkError) {
    try await change { $0.stopAllowing(key) }
  }

  /// This Mac no longer opens the Mac with this key as paired; saves the list.
  ///
  /// - Parameter key: Its key's hash.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func stopOpening(_ key: KeyHash) async throws(LinkError) {
    try await change { $0.stopOpening(key) }
  }

  /// The Mac with this key now goes by `name`, as one renamed in Echo there says when it comes back; saves the list.
  /// A Mac no longer paired stays unpaired.
  ///
  /// - Parameters:
  ///   - key: Its key's hash.
  ///   - name: Its name now.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func rename(_ key: KeyHash, to name: String) async throws(LinkError) {
    try await change { $0.rename(key, to: name) }
  }

  // Every connection remembers the Mac it reached: only a change is signed and saved, on the list as last saved, and
  // only holding the lock.
  private func change(_ apply: (inout PairedMacs) -> Void) async throws(LinkError) {
    try await lock.holding { held throws(LinkError) in
      guard held, reread(saving: true), let serial else {
        throw .pairedMacsUnsaved
      }
      var next = list
      apply(&next)
      guard next != list else {
        return
      }
      self.serial = try copies.save(next, after: serial)
      list = next
      lossStands = false
    }
  }

  // Reads the list again when another copy of Echo saved it since this one last read or saved, holding the lock only
  // then.
  private func refresh() async {
    guard copies.seal.latest != serial else {
      return
    }
    await lock.holding { held in _ = reread(saving: held) }
  }

  // The same, for a caller in the lock: whether `list` is the newest saved, so a change may be saved on it, a copy
  // behind repaired only while `saving`. A serial that can't be read now says no, as does a newer list that can't be
  // trusted, which leaves none in memory.
  private func reread(saving: Bool) -> Bool {
    guard let latest = copies.seal.latest else {
      return false
    }
    guard latest != serial else {
      return true
    }
    let (_, choice) = copies.choose(recording: saving)
    switch choice.start {
    case .list(let macs, let read):
      list = macs
      serial = saving && choice.behind ? copies.repair(macs, readAt: read) ?? read : read
      lossStands = false
      return true
    // As a Keychain that couldn't say at launch says now: no list was ever saved.
    case .empty:
      list = PairedMacs()
      serial = latest
      return true
    // Only read: the next read tries again.
    case .unconfirmed:
      list = PairedMacs()
      serial = nil
      return false
    // No Mac in a list given up is let in; the loss is said at the next launch.
    case .lost:
      list = PairedMacs()
      Log.trust.error("The newest paired list couldn't be trusted")
      return false
    }
  }
}
