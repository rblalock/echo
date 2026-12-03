/// A Mac seen on the tailnet, which may run Echo.
public struct FoundMac: Equatable, Sendable {
  /// The name it goes by on the tailnet.
  public var name: String
  /// The address to dial.
  public var address: String
  /// Whether the tailnet sees it online now.
  public var online: Bool

  /// Creates a found Mac.
  ///
  /// - Parameters:
  ///   - name: Its name on the tailnet.
  ///   - address: The address to dial.
  ///   - online: Whether it is online.
  public init(name: String, address: String, online: Bool) {
    self.name = name
    self.address = address
    self.online = online
  }
}
