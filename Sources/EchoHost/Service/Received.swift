/// What last arrived from the Mac connected, for the banner.
public struct Received: Equatable, Sendable {
  /// The first item's name, as it landed.
  public var name: String
  /// How many items were dropped together, folders counting as one.
  public var count: Int
  /// Which arrival of the session it is, so a second of the same name shows the banner again.
  public var number: Int

  /// Creates what arrived.
  public init(name: String, count: Int, number: Int) {
    self.name = name
    self.count = count
    self.number = number
  }
}
