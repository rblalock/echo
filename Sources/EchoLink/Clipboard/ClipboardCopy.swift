import EchoWire
import Foundation

/// What was copied on this Mac since Echo last looked.
public enum ClipboardCopy: Equatable, Sendable {
  /// Text to send.
  case text(ClipboardText)
  /// Files and folders, on this Mac: the files a copy in Finder names.
  case files([URL])
  /// A picture, as PNG: a screenshot copied to the clipboard, or an image copied from an app.
  case picture(Data)
  /// Something was copied, but macOS would ask the person before Echo reads it.
  case notAllowed
}
