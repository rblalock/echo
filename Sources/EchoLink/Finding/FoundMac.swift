/// A Mac found on the tailnet or the local network, which may run Echo.
public struct FoundMac: Equatable, Sendable {
  /// The name it was found by.
  public var name: String
  /// The address to dial.
  public var address: String
  /// Whether it is online: as the tailnet says, or always for one found on the local network.
  public var online: Bool

  /// Creates a found Mac.
  ///
  /// - Parameters:
  ///   - name: The name it was found by.
  ///   - address: The address to dial.
  ///   - online: Whether it is online.
  public init(name: String, address: String, online: Bool) {
    self.name = name
    self.address = address
    self.online = online
  }

  private static let hostCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789.-")
  private static let longestHost = 253

  /// The text as a host name to dial, lowercased, or nil when it isn't one: empty, too long, or with a character no
  /// host name has.
  ///
  /// - Parameter text: A host name as found.
  /// - Returns: It lowercased, or nil.
  static func host(_ text: String) -> String? {
    let lowered = text.lowercased()
    guard !lowered.isEmpty, lowered.count <= longestHost, lowered.allSatisfy(hostCharacters.contains) else {
      return nil
    }
    return lowered
  }
}
