/// Which Mac may send a control message; anything from the other one is refused.
public enum Sender: Sendable {
  /// Only the viewer.
  case viewer
  /// Only the shared Mac.
  case sharedMac
  /// Either Mac.
  case either
}
