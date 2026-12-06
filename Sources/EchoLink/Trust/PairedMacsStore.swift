import Foundation

/// The paired Macs, kept in one signed file that every change rewrites whole before it is seen. Every read and change
/// starts from the newest saved list, so another copy of Echo running at the same time, as during Reopen, never has a
/// Forget undone.
public actor PairedMacsStore {
  private let file: URL
  private let seal: Seal
  private var list: PairedMacs
  // The serial `list` was read or saved under, to tell when another copy of Echo has saved since; nil when the
  // Keychain couldn't say.
  private var serial: UInt64?
  /// Whether the saved list was damaged and set aside at launch, so the person pairs again.
  public nonisolated let startedOver: Bool

  /// Reads the list saved at `file`. A file that can't be read, or that this Mac didn't sign, is moved aside, next to
  /// it, and the list starts empty, so a damaged or altered file never stops Echo or lets a Mac in.
  ///
  /// - Parameters:
  ///   - file: Where the list lives.
  ///   - seal: Signs and checks the list.
  public init(file: URL, seal: Seal) {
    self.file = file
    self.seal = seal
    do {
      list = try PairedMacs.load(from: file, seal: seal)
      startedOver = false
    } catch {
      let aside = file.deletingPathExtension()
        .appendingPathExtension("damaged.json")
      try? FileManager.default.removeItem(at: aside)
      try? FileManager.default.moveItem(at: file, to: aside)
      list = PairedMacs()
      startedOver = true
    }
    serial = seal.latest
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
    serial = try next.save(to: file, seal: seal)
    list = next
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
    serial = try next.save(to: file, seal: seal)
    list = next
  }

  // Reads the file again when another copy of Echo saved it since this one last read or saved. A newer list that can't
  // be read leaves the one in memory and says so, so no change is written over it; setting it aside is the next
  // launch's.
  @discardableResult
  private func refresh() -> Bool {
    guard let latest = seal.latest, latest != serial else {
      return true
    }
    do {
      list = try PairedMacs.load(from: file, seal: seal)
      serial = latest
      return true
    } catch {
      Log.trust.error("A newer paired list another copy of Echo saved couldn't be read")
      return false
    }
  }
}
