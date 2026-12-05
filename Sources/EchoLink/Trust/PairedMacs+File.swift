import Foundation

extension PairedMacs {
  /// Reads the list saved at `url`; no file is an empty list.
  ///
  /// - Parameters:
  ///   - url: The file.
  ///   - seal: Checks the list was saved by this Mac's Echo.
  /// - Returns: The list.
  /// - Throws: ``LinkError/pairedMacsUnreadable`` when the file is there but isn't a list this Mac signed, or is an
  ///   older one than it last saved.
  public static func load(from url: URL, seal: Seal) throws(LinkError) -> PairedMacs {
    guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
      return PairedMacs()
    }
    do {
      let decoder = JSONDecoder()
      let data = try Data(contentsOf: url)
      // Read once: each read asks the Keychain.
      let latest = seal.latest
      // A list from before serials, while none is known to be recorded: read once, and saved again with one.
      if (latest ?? 0) == 0, let old = try? decoder.decode(UnnumberedList.self, from: data),
        seal.verifies(old.seal, of: old.list)
      {
        let macs = try decoder.decode(PairedMacs.self, from: old.list)
        _ = try? macs.save(to: url, seal: seal)
        return macs
      }
      let sealed = try decoder.decode(SealedList.self, from: data)
      // A serial that can't be read now can't show a rollback; the signature still must hold.
      guard seal.verifies(sealed.seal, of: SealedList.signed(sealed.list, serial: sealed.serial)),
        sealed.serial >= latest ?? 0
      else {
        throw LinkError.pairedMacsUnreadable
      }
      let macs = try decoder.decode(PairedMacs.self, from: sealed.list)
      if let latest, sealed.serial > latest {
        seal.record(sealed.serial)
      }
      return macs
    } catch {
      throw .pairedMacsUnreadable
    }
  }

  /// Saves the list to `url`, signed under the next serial, replacing the file whole.
  ///
  /// - Parameters:
  ///   - url: The file.
  ///   - seal: Signs the list.
  /// - Returns: The serial it was saved under.
  /// - Throws: ``LinkError/pairedMacsUnsaved`` when it can't be signed or written.
  @discardableResult
  public func save(to url: URL, seal: Seal) throws(LinkError) -> UInt64 {
    let encoder = JSONEncoder()
    do {
      let list = try encoder.encode(self)
      // Saving without knowing the newest serial could write one lower than it: not until the Keychain answers.
      guard let latest = seal.latest else {
        throw LinkError.pairedMacsUnsaved
      }
      let serial = latest + 1
      guard let signature = seal.sign(SealedList.signed(list, serial: serial)) else {
        throw LinkError.pairedMacsUnsaved
      }
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try encoder.encode(SealedList(serial: serial, list: list, seal: signature))
        .write(to: url, options: .atomic)
      seal.record(serial)
      return serial
    } catch {
      throw .pairedMacsUnsaved
    }
  }
}
