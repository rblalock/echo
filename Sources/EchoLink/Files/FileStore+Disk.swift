import EchoWire
import Foundation
import System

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
        return written(handle)
      },
      reopen: { path, length in
        // Truncating leaves the handle at the new end, where the rest is written.
        guard let url = place(path), let handle = opened(url, .writeOnly), let size = try? handle.seekToEnd(),
          size >= length, (try? handle.truncate(atOffset: length)) != nil
        else {
          return nil
        }
        return written(handle)
      },
      read: { path in
        guard let url = place(path), let handle = opened(url, .readOnly) else {
          return nil
        }
        return FileRead(
          read: { count in
            do {
              return try handle.read(upToCount: count) ?? Data()
            } catch {
              return nil
            }
          },
          close: { try? handle.close() }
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

  private static func written(_ handle: FileHandle) -> FileWrite {
    FileWrite(
      write: { (try? handle.write(contentsOf: $0)) != nil },
      close: { (try? handle.close()) != nil }
    )
  }

  // Opens a file made earlier, never through a link and never anything but a plain file: a link put in its place since
  // is refused, not followed, and a pipe there neither blocks the open, which doesn't wait, nor is used.
  private static func opened(_ url: URL, _ mode: FileDescriptor.AccessMode) -> FileHandle? {
    let path = url.path(percentEncoded: false)
    guard let descriptor = try? FileDescriptor.open(FilePath(path), mode, options: [.noFollow, .nonBlocking]) else {
      return nil
    }
    let handle = FileHandle(fileDescriptor: descriptor.rawValue, closeOnDealloc: true)
    let type = (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
    return type == .typeRegular ? handle : nil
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
