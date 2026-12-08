import Foundation

/// The file that holds a copy of the signed list of paired Macs beside the Keychain's, where Echo kept it before the
/// Keychain did. Older builds of Echo, as one an update that didn't finish puts back, read only the file; the
/// Keychain's copy stands when the file is gone, as when an uninstaller moved Echo's folder away.
struct ListFile: Sendable {
  private let url: URL

  /// Names the file.
  ///
  /// - Parameter url: Where it is.
  init(_ url: URL) {
    self.url = url
  }

  /// The list in the file, checked as the Keychain's is. A list from before serials is trusted only while no serial
  /// is recorded, so it can't stand in for a newer one.
  ///
  /// - Parameters:
  ///   - seal: Checks the signature.
  ///   - latest: The newest serial saved, read before the file.
  /// - Returns: What it held; ``ListReading/unknown`` when it is there but couldn't be read now.
  func read(seal: Seal, latest: UInt64) -> ListReading {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return .absent
    } catch {
      Log.trust.error("The paired list's file couldn't be read: \(error.localizedDescription, privacy: .public)")
      return .unknown
    }
    let decoder = JSONDecoder()
    if latest == 0, let old = try? decoder.decode(UnnumberedList.self, from: data),
      seal.verifies(old.seal, of: old.list),
      let macs = try? decoder.decode(PairedMacs.self, from: old.list)
    {
      return .trusted(macs, serial: 0)
    }
    return ListReading(sealed: data, seal: seal, latest: latest)
  }

  /// Keeps `data` in the file in place of what it held, making Echo's folder again if it was moved away. A copy that
  /// can't be written is only logged, as the Keychain's stands.
  ///
  /// - Parameter data: The signed list.
  func write(_ data: Data) {
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url, options: .atomic)
    } catch {
      Log.trust.error("The paired list's file wasn't written: \(error.localizedDescription, privacy: .public)")
    }
  }
}
