/// What last went between this Mac and the Mac connected, for the banner: files that arrived, or files it fetched.
public struct Transferred: Equatable, Sendable {
  /// Which way the files went.
  public enum Way: Equatable, Sendable {
    /// Dropped or pasted here by the Mac connected.
    case arrived
    /// Copied here and fetched by the Mac connected.
    case sent
  }

  /// The first item's name.
  public var name: String
  /// How many items went together, folders counting as one.
  public var count: Int
  /// Which way they went.
  public var way: Way
  /// Which transfer of the session it is, so a second of the same name shows the banner again.
  public var number: Int

  /// Creates what went.
  public init(name: String, count: Int, way: Way, number: Int) {
    self.name = name
    self.count = count
    self.way = way
    self.number = number
  }
}
