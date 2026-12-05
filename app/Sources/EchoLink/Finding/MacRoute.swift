/// Where a Mac was found, which says how it is reached.
public enum MacRoute: Equatable, Sendable {
  /// On the person's tailnet.
  case tailnet
  /// On this Mac's local network.
  case network
}
