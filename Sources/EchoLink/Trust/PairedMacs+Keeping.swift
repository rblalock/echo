import Foundation

extension PairedMacs {
  /// Saves the list in `keeping` and in `file`, signed under the next serial, in place of the copies they held.
  ///
  /// - Parameters:
  ///   - keeping: Where the list is kept.
  ///   - file: The file that holds a copy for older builds of Echo, if any.
  ///   - seal: Signs the list.
  ///   - read: The serial of the list it replaces, as read.
  /// - Returns: The serial it was saved under: one past `read`, so one that couldn't be recorded is never used twice.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when a newer list was saved since `read`, or the list can't be signed
  ///   or kept; neither copy changes then.
  @discardableResult
  func save(
    to keeping: ListKeeping,
    copyingTo file: ListFile? = nil,
    seal: Seal,
    after read: UInt64
  ) throws(LinkError) -> UInt64 {
    // Saving without knowing the newest serial could write one lower than it: not until the Keychain answers.
    guard let latest = seal.latest, latest <= read else {
      throw .pairedMacsUnsaved
    }
    let serial = read + 1
    let encoder = JSONEncoder()
    guard let list = try? encoder.encode(self),
      let signature = seal.sign(SealedList.signed(list, serial: serial)),
      let sealed = try? encoder.encode(SealedList(serial: serial, list: list, seal: signature))
    else {
      throw .pairedMacsUnsaved
    }
    // The Keychain first: one that refuses leaves both copies as they were.
    try keeping.write(sealed)
    file?.write(sealed)
    seal.record(serial)
    return serial
  }
}
