/// A Mac as the list of Macs shows it.
public struct ListedMac: Equatable, Sendable {
  /// What tells its row apart: the address it is opened at, or, for a paired Mac that isn't there, an identity of its
  /// own, so no row is ever another Mac's.
  public var id: String
  /// Its name: as paired, else as found.
  public var name: String
  /// The address to open it at; nil for a paired Mac whose address another paired Mac now answers at.
  public var address: String?
  /// Whether it is online; nil when nothing says.
  public var online: Bool?
  /// Whether it answered as sharing; nil until it has been asked.
  public var sharing: Bool?
  /// Whether a paired Mac answered at its address with another key: Echo was installed there again, or it is
  /// another Mac.
  public var otherKey: Bool
  /// The key it was paired with; nil for a Mac found but never paired. Unlike its address, it stays the same wherever
  /// the Mac is found.
  public var pairedKey: KeyHash?

  /// Creates a listed Mac.
  ///
  /// - Parameters:
  ///   - id: What tells its row apart.
  ///   - name: Its name.
  ///   - address: The address to open it at, or nil when it can't be opened.
  ///   - online: Whether it is online, if known.
  ///   - sharing: Whether it answered as sharing, if asked.
  ///   - otherKey: Whether a paired Mac answered at its address with another key.
  ///   - pairedKey: The key it was paired with, if it was.
  public init(
    id: String,
    name: String,
    address: String?,
    online: Bool?,
    sharing: Bool?,
    otherKey: Bool,
    pairedKey: KeyHash? = nil
  ) {
    self.id = id
    self.name = name
    self.address = address
    self.online = online
    self.sharing = sharing
    self.otherKey = otherKey
    self.pairedKey = pairedKey
  }
}
