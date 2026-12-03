/// Another Mac this one is paired with.
public struct PairedMac: Equatable, Sendable, Codable {
  /// Its name, as people call it.
  public var name: String
  /// Where to reach it: a host name or address; nil for a Mac that has only connected to this one.
  public var address: String?
  /// Its key's hash, which a connection must present.
  public var key: KeyHash
  /// Whether it may connect to this Mac: only when the person here allowed it, never because this Mac connected
  /// to it.
  public var mayConnectHere: Bool
  /// Whether, connected here, it may control this Mac as well as watch it.
  public var mayControl: Bool

  /// Creates a paired Mac.
  ///
  /// - Parameters:
  ///   - name: Its name.
  ///   - address: A host name or address, or nil when it was the one connecting.
  ///   - key: Its key's hash.
  ///   - mayConnectHere: Whether the person here allowed it to connect.
  ///   - mayControl: Whether it may control this Mac too.
  public init(name: String, address: String?, key: KeyHash, mayConnectHere: Bool, mayControl: Bool = true) {
    self.name = name
    self.address = address
    self.key = key
    self.mayConnectHere = mayConnectHere
    self.mayControl = mayControl
  }

  /// Reads a saved Mac; a list saved before it said whether a Mac may control lets it, as it could then.
  ///
  /// - Parameter decoder: The decoder.
  /// - Throws: When the saved Mac isn't readable.
  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    name = try values.decode(String.self, forKey: .name)
    address = try values.decodeIfPresent(String.self, forKey: .address)
    key = try values.decode(KeyHash.self, forKey: .key)
    mayConnectHere = try values.decode(Bool.self, forKey: .mayConnectHere)
    mayControl = try values.decodeIfPresent(Bool.self, forKey: .mayControl) ?? true
  }
}
