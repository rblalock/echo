/// What became of a transfer that arrived whole.
public enum FileOutcome: UInt8, Sendable {
  /// It was saved.
  case saved = 1
  /// It was saved and opened.
  case opened = 2
  /// It was dropped where it was asked to be.
  case dropped = 3
  /// It was put on the clipboard.
  case onClipboard = 4
  /// It couldn't be dropped or saved where it was let go, so it waits in the receiver's own folder, shown in Finder.
  case shown = 5
}
