import Foundation

/// The paired Macs, kept signed in the Keychain, with a copy in a file for older builds of Echo. Every change replaces
/// the list whole before it is seen, and every read and change starts from the newest saved list, so a Forget saved by
/// another copy of Echo running at the same time, as during Reopen, is never written over by this one. Two changes
/// saved at the same moment are the exception: the one either copy reads next stands, and the other is lost, though the
/// copy that made it goes by it until another change is saved.
public actor PairedMacsStore {
  private let keeping: ListKeeping
  private let file: ListFile?
  private let seal: Seal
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
  /// is saved. While the Keychain can't say what it holds, nothing is saved until it can.
  ///
  /// - Parameters:
  ///   - keeping: Where the list is kept.
  ///   - seal: Signs and checks the list.
  ///   - file: Where a copy is kept for older builds of Echo, which read only the file; nil for none.
  public init(keeping: ListKeeping, seal: Seal, file: URL? = nil) {
    let copy = file.map(ListFile.init)
    self.keeping = keeping
    self.file = copy
    self.seal = seal
    let latest = seal.latest
    let choice = Self.choose(latest: latest, keeping: keeping, file: copy, seal: seal)
    switch choice.start {
    case .list(let macs, let read):
      list = macs
      serial = read
      loss = nil
      if choice.behind, let saved = Self.repair(macs, readAt: max(latest ?? 0, read), keeping, copy, seal) {
        serial = saved
      }
    case .empty:
      list = PairedMacs()
      serial = latest
      loss = nil
    case .unconfirmed(let macs):
      list = macs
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
  public func acceptLoss() {
    guard lossStands, refresh(), lossStands,
      let saved = Self.save(PairedMacs(), keeping: keeping, file: file, seal: seal)
    else {
      return
    }
    serial = saved
    lossStands = false
  }

  /// The Macs, in the order they were paired.
  public var macs: [PairedMac] {
    refresh()
    return list.macs
  }

  /// The Mac with this key, if it is paired.
  ///
  /// - Parameter key: A key's hash from a connection.
  /// - Returns: The Mac, or nil.
  public func mac(with key: KeyHash) -> PairedMac? {
    refresh()
    return list.mac(with: key)
  }

  /// The key paired last at exactly this address, if any.
  ///
  /// - Parameter address: The host name or address a viewer dialled.
  /// - Returns: The key, or nil.
  public func key(at address: String) -> KeyHash? {
    refresh()
    return list.macs
      .last { $0.address == address }?
      .key
  }

  /// Adds or updates a Mac and saves the list.
  ///
  /// - Parameter mac: The Mac.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func remember(_ mac: PairedMac) throws(LinkError) {
    guard refresh() else {
      throw .pairedMacsUnsaved
    }
    var next = list
    next.remember(mac)
    // Every connection remembers the Mac it reached; only a change is signed and written.
    guard next != list else {
      return
    }
    serial = try next.save(to: keeping, copyingTo: file, seal: seal)
    list = next
    lossStands = false
  }

  /// The Mac with this key may no longer open this one without asking; saves the list.
  ///
  /// - Parameter key: Its key's hash.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func stopAllowing(_ key: KeyHash) throws(LinkError) {
    try change { $0.stopAllowing(key) }
  }

  /// This Mac no longer opens the Mac with this key as paired; saves the list.
  ///
  /// - Parameter key: Its key's hash.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func stopOpening(_ key: KeyHash) throws(LinkError) {
    try change { $0.stopOpening(key) }
  }

  /// The Mac with this key now goes by `name`, as one renamed in Echo there says when it comes back; saves the list.
  /// A Mac no longer paired stays unpaired.
  ///
  /// - Parameters:
  ///   - key: Its key's hash.
  ///   - name: Its name now.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func rename(_ key: KeyHash, to name: String) throws(LinkError) {
    try change { $0.rename(key, to: name) }
  }

  private func change(_ apply: (inout PairedMacs) -> Void) throws(LinkError) {
    guard refresh() else {
      throw .pairedMacsUnsaved
    }
    var next = list
    apply(&next)
    guard next != list else {
      return
    }
    serial = try next.save(to: keeping, copyingTo: file, seal: seal)
    list = next
    lossStands = false
  }

  // Reads the list again when another copy of Echo saved it since this one last read or saved. A newer list that
  // can't be trusted leaves the one in memory and says so, so no change is written over it.
  @discardableResult
  private func refresh() -> Bool {
    guard let latest = seal.latest, latest != serial else {
      return true
    }
    let choice = Self.choose(latest: latest, keeping: keeping, file: file, seal: seal)
    switch choice.start {
    case .list(let macs, let read):
      list = macs
      serial = read
      lossStands = false
      if choice.behind, let saved = Self.repair(macs, readAt: max(latest, read), keeping, file, seal) {
        serial = saved
      }
      return true
    // As a Keychain that couldn't say at launch says now: no list was ever saved.
    case .empty:
      list = PairedMacs()
      serial = latest
      return true
    // Only read: the next read tries again.
    case .unconfirmed(let macs):
      list = macs
      serial = nil
      return false
    // No Mac in a list given up is let in; the loss is said at the next launch.
    case .lost:
      list = PairedMacs()
      Log.trust.error("The newest paired list couldn't be trusted")
      return false
    }
  }

  // Reads the serial before either copy, as a save records it after both, so no copy is taken for older than it is.
  private static func choose(latest: UInt64?, keeping: ListKeeping, file: ListFile?, seal: Seal) -> ListChoice {
    guard let latest else {
      return .unconfirmed
    }
    let fromFile = file?.read(seal: seal, latest: latest)
    let kept = ListReading(keeping.read(), seal: seal, latest: latest)
    let choice = ListChoice(latest: latest, kept: kept, file: fromFile)
    // A list saved while its serial couldn't be kept raises the serial to its own.
    if case .list(_, let serial) = choice.start, serial > latest {
      seal.record(serial)
    }
    return choice
  }

  // Saves `macs`, read under `read`, again in both copies when one is behind, unless another copy of Echo saved since,
  // which the next read repairs instead: that save may be a change `macs` lacks.
  private static func repair(
    _ macs: PairedMacs,
    readAt read: UInt64,
    _ keeping: ListKeeping,
    _ file: ListFile?,
    _ seal: Seal
  ) -> UInt64? {
    guard seal.latest == read else {
      return nil
    }
    return save(macs, keeping: keeping, file: file, seal: seal)
  }

  // Saves `macs` in both copies; nil when the Keychain couldn't keep it, and neither copy changed.
  private static func save(_ macs: PairedMacs, keeping: ListKeeping, file: ListFile?, seal: Seal) -> UInt64? {
    do throws(LinkError) {
      return try macs.save(to: keeping, copyingTo: file, seal: seal)
    } catch {
      Log.trust.error("The paired list couldn't be saved to both copies")
      return nil
    }
  }
}
