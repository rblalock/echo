import Foundation

extension FileSource {
  /// This Mac's disk, through `FileManager`.
  public static var disk: FileSource {
    FileSource(
      look: { url in
        let path = url.path(percentEncoded: false)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else {
          return nil
        }
        let date = attributes[.modificationDate] as? Date
        let changed = date.map(seconds) ?? 0
        switch attributes[.type] as? FileAttributeType {
        case .typeRegular:
          let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
          let mode = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
          return .file(size: size, runs: mode & executable != 0, changed: changed)
        case .typeDirectory:
          return .folder(changed: changed)
        case .typeSymbolicLink:
          guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else {
            return nil
          }
          return .link(to: target, changed: changed)
        default:
          return .other
        }
      },
      list: { url in
        try? FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))
      },
      open: { url in
        guard let handle = try? FileHandle(forReadingFrom: url) else {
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
      }
    )
  }

  // Any of the owner's, the group's or everyone's execute bits.
  private static let executable = 0o111

  private static func seconds(_ date: Date) -> UInt64 {
    UInt64(max(0, date.timeIntervalSince1970))
  }
}
