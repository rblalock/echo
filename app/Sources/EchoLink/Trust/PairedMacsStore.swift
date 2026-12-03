import Foundation

/// The paired Macs, kept in one signed file that every change rewrites whole before it is seen.
public actor PairedMacsStore {
  private let file: URL
  private let seal: Seal
  private var list: PairedMacs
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
  }

  /// The Macs, in the order they were paired.
  public var macs: [PairedMac] {
    list.macs
  }

  /// The Mac with this key, if it is paired.
  ///
  /// - Parameter key: A key's hash from a connection.
  /// - Returns: The Mac, or nil.
  public func mac(with key: KeyHash) -> PairedMac? {
    list.mac(with: key)
  }

  /// The key paired last at exactly this address, if any.
  ///
  /// - Parameter address: The host name or address a viewer dialled.
  /// - Returns: The key, or nil.
  public func key(at address: String) -> KeyHash? {
    list.macs
      .last { $0.address == address }?
      .key
  }

  /// Adds or updates a Mac and saves the list.
  ///
  /// - Parameter mac: The Mac.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when the list can't be saved; nothing changes then.
  public func remember(_ mac: PairedMac) throws(LinkError) {
    var next = list
    next.remember(mac)
    // Every connection remembers the Mac it reached; only a change is signed and written.
    guard next != list else {
      return
    }
    try next.save(to: file, seal: seal)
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

  private func change(_ apply: (inout PairedMacs) -> Void) throws(LinkError) {
    var next = list
    apply(&next)
    guard next != list else {
      return
    }
    try next.save(to: file, seal: seal)
    list = next
  }
}
