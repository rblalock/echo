import Foundation

/// What the viewer pasted, once it arrived whole, for this Mac's clipboard.
enum Pasted: Equatable, Sendable {
  /// Files and folders, where they are kept.
  case files([URL])
  /// A picture's PNG bytes, which never touched the disk.
  case picture(Data)
}
