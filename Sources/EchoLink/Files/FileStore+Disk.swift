import EchoWire
import Foundation

extension FileStore {
  // What an item may be: read by all and written by its owner, and run by all when it came able to run. Never a
  // set-user or set-group bit.
  private static let plain = 0o644
  private static let running = 0o755

  /// A folder on this Mac's disk, which must exist. Every file and folder made in it is quarantined.
  ///
  /// - Parameter root: The folder.
  /// - Returns: The store.
  public static func disk(at root: URL) -> FileStore {
    let rootPath = root.path(percentEncoded: false)
    let place: @Sendable ([String]) -> URL? = { path in
      guard fits(rootPath, path) else {
        return nil
      }
      return path.reduce(root) { $0.appending(path: $1, directoryHint: .notDirectory) }
    }
    return FileStore(
      folder: { path in
        guard let url = place(path),
          (try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)) != nil
        else {
          return false
        }
        return quarantined(url)
      },
      file: { path in
        // Made with O_EXCL: nothing there is replaced, and a link there is never followed.
        let empty = Data()
        guard let url = place(path), (try? empty.write(to: url, options: .withoutOverwriting)) != nil,
          quarantined(url), let handle = try? FileHandle(forWritingTo: url)
        else {
          return nil
        }
        return FileWrite(
          write: { (try? handle.write(contentsOf: $0)) != nil },
          close: { (try? handle.close()) != nil }
        )
      },
      link: { path, target in
        guard let url = place(path) else {
          return false
        }
        do {
          try FileManager.default.createSymbolicLink(
            atPath: url.path(percentEncoded: false),
            withDestinationPath: target
          )
          return true
        } catch {
          return false
        }
      },
      settle: { path, item, changed in
        guard let url = place(path) else {
          return false
        }
        let mode =
          switch item {
          case .file(_, let runs): runs ? running : plain
          case .folder, .link: running
          }
        let attributes: [FileAttributeKey: Any] = [
          .posixPermissions: mode,
          .modificationDate: Date(timeIntervalSince1970: TimeInterval(changed)),
        ]
        do {
          try FileManager.default.setAttributes(attributes, ofItemAtPath: url.path(percentEncoded: false))
          return true
        } catch {
          return false
        }
      },
      discard: {
        try? FileManager.default.removeItem(at: root)
      }
    )
  }

  // Everything that arrives is quarantined, as a download is, so macOS checks a program the first time it is opened.
  private static func quarantined(_ url: URL) -> Bool {
    var url = url
    var values = URLResourceValues()
    values.quarantineProperties = [
      "LSQuarantineAgentName": "Echo",
      "LSQuarantineType": "LSQuarantineTypeOtherDownload",
    ]
    return (try? url.setResourceValues(values)) != nil
  }
}
