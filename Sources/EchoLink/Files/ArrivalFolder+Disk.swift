import AppKit

extension ArrivalFolder {
  // Only the person here may look in what is arriving.
  private static let ownerOnly = 0o700

  /// Files that arrive in a folder of Echo's own, made as the first one comes and removed by ``clear``, and kept once
  /// whole in Echo's kept folder.
  ///
  /// - Parameters:
  ///   - folder: The session's folder, inside Echo's own in Application Support.
  ///   - kept: Echo's kept folder.
  /// - Returns: The folder.
  public static func disk(at folder: URL, keeping kept: URL) -> ArrivalFolder {
    let made: @Sendable () -> Bool = {
      let attributes: [FileAttributeKey: Any] = [.posixPermissions: ownerOnly]
      let made: Void? = try? FileManager.default
        .createDirectory(at: folder, withIntermediateDirectories: true, attributes: attributes)
      return made != nil
    }
    return ArrivalFolder(
      room: {
        guard made() else {
          return nil
        }
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
      },
      arrival: {
        let arrival = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        guard made(), (try? FileManager.default.createDirectory(at: arrival, withIntermediateDirectories: false)) != nil
        else {
          return nil
        }
        return (FileStore.disk(at: arrival), arrival)
      },
      keep: { KeptFolder.keep($0, in: kept, now: .now) },
      reveal: { items in
        let there = items.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
        await MainActor.run {
          NSWorkspace.shared.activateFileViewerSelecting(there)
        }
      },
      clear: {
        try? FileManager.default.removeItem(at: folder)
        KeptFolder.prune(kept, now: .now)
      }
    )
  }
}
