import EchoLink

/// Where connecting to a Mac has got to.
public enum ViewerState: Equatable, Sendable {
  /// Reaching the Mac.
  case connecting
  /// Pairing: the person compares this code with the one the other Mac shows.
  case comparing(PairingCode)
  /// Connected.
  case connected(Watching)
}
