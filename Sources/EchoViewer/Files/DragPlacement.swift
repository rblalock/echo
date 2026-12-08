/// What a drag out of the picture put where the drop asked: the items placed, of those asked for so far, and where.
public struct DragPlacement: Equatable, Sendable {
  /// The name of the folder the first placed went to.
  public let folder: String
  /// The first item placed, by name.
  public let first: String
  /// How many were placed.
  public let placed: Int
  /// How many the drop had asked for.
  public let asked: Int

  /// A placement; nil when nothing was placed.
  ///
  /// - Parameters:
  ///   - folder: The name of the folder the first placed went to.
  ///   - first: The first item placed, by name.
  ///   - placed: How many were placed.
  ///   - asked: How many the drop had asked for.
  public init?(folder: String, first: String, placed: Int, asked: Int) {
    guard placed > 0, placed <= asked else {
      return nil
    }
    self.folder = folder
    self.first = first
    self.placed = placed
    self.asked = asked
  }

  /// Whether every item asked for was placed.
  public var isWhole: Bool {
    placed == asked
  }
}
