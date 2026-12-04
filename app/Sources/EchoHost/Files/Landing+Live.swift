import AppKit
import EchoLink

extension Landing {
  // Only the person here may look in what is arriving.
  private static let ownerOnly = 0o700

  /// Files that arrive in a folder of Echo's own, made as the first one comes and removed by ``clear``, and kept once
  /// whole in Echo's kept folder.
  ///
  /// - Parameters:
  ///   - folder: The session's folder, inside Echo's own in Application Support.
  ///   - kept: Echo's kept folder.
  /// - Returns: The landing.
  static func live(at folder: URL, keeping kept: URL) -> Landing {
    let made: @Sendable () -> Bool = {
      let attributes: [FileAttributeKey: Any] = [.posixPermissions: ownerOnly]
      let made: Void? = try? FileManager.default
        .createDirectory(at: folder, withIntermediateDirectories: true, attributes: attributes)
      return made != nil
    }
    return Landing(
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
      spot: { spot(at: $0) },
      save: { save($0, into: $1) },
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

  // The window at the point, as the window server lists them front to back: one of Echo's own; the desktop, below
  // every window, whose folder is known; or another app's, Finder's too, whose windows don't say their folder.
  private static func spot(at point: CGPoint) -> DropSpot {
    guard let window = FrontWindow.at(point, in: ScreenWindows.listed()) else {
      return DropSpot()
    }
    if window.owner == ProcessInfo.processInfo.processIdentifier {
      return DropSpot(window: window.number, isEcho: true)
    }
    if window.isDesktop {
      return DropSpot(window: window.number, folder: URL.desktopDirectory)
    }
    return DropSpot(window: window.number)
  }

  // Each item under the first free name in the folder: moved, as it is Echo's own copy.
  private static func save(_ items: [URL], into folder: URL) -> String? {
    var first: String?
    for (index, item) in items.enumerated() {
      let name = item.lastPathComponent
      let numbered = (2...FreeName.most).lazy
        .map { FreeName.numbered(name, $0) }
      let names = [name] + numbered
      var saved: String?
      for candidate in names {
        do {
          try FileManager.default.moveItem(at: item, to: folder.appending(path: candidate))
          saved = candidate
          break
        } catch CocoaError.fileWriteFileExists {
          continue
        } catch {
          break
        }
      }
      guard let saved else {
        return nil
      }
      if index == 0 {
        first = saved
      }
    }
    return first
  }
}
