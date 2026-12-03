import EchoWire

/// What was copied on this Mac since Echo last looked.
public enum ClipboardCopy: Equatable, Sendable {
  /// Text to send.
  case text(ClipboardText)
  /// Something was copied, but macOS would ask the person before Echo reads it.
  case notAllowed
}
