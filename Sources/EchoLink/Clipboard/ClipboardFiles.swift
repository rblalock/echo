import Foundation

/// Files or a picture that came whole from the other Mac, for this Mac's clipboard.
public enum ClipboardFiles: Equatable, Sendable {
  /// Files and folders, where they are kept.
  case files([URL])
  /// A picture's PNG bytes, which never touched the disk.
  case picture(Data)
}
