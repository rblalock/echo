import CoreGraphics

/// What changed in a picture, as tiles of 32 pixels: rectangles that overlap, within one capture or over several in a
/// row, count once, so a region redrawn by every capture of a scroll is that region, not that region many times.
struct ChangedArea: Equatable, Sendable {
  private static let tile = 32

  private let width: Int
  private let height: Int
  private var tiles: Set<Int>
  private var whole: Bool

  /// What changed in a picture of this size.
  ///
  /// - Parameters:
  ///   - rects: The changed rectangles, in pixels; nil when nothing says, and the whole picture counts.
  ///   - width: The picture's width in pixels.
  ///   - height: Its height.
  init(_ rects: [CGRect]?, width: Int, height: Int) {
    self.width = width
    self.height = height
    tiles = []
    whole = rects == nil
    for rect in rects ?? [] {
      add(rect)
    }
  }

  /// The pixels changed, a little more at the edges of the tiles, never more than the picture.
  var pixels: Int {
    whole ? width * height : min(width * height, tiles.count * Self.tile * Self.tile)
  }

  /// What changed in either.
  ///
  /// - Parameter other: What changed in a later picture of the same size.
  /// - Returns: Both together.
  func union(_ other: ChangedArea) -> ChangedArea {
    var both = self
    both.whole = whole || other.whole || width != other.width || height != other.height
    if !both.whole {
      both.tiles.formUnion(other.tiles)
    }
    return both
  }

  private mutating func add(_ rect: CGRect) {
    guard !whole else {
      return
    }
    let columns = (width + Self.tile - 1) / Self.tile
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    let inside = rect.intersection(bounds)
    guard !inside.isNull, !inside.isEmpty else {
      return
    }
    // The whole picture, as a scroll of a full-screen window gives, needs no tiles: a 4K screen has about 7,500.
    guard inside != bounds else {
      whole = true
      return
    }
    let left = Int(inside.minX) / Self.tile
    let right = (Int(inside.maxX.rounded(.up)) - 1) / Self.tile
    let top = Int(inside.minY) / Self.tile
    let bottom = (Int(inside.maxY.rounded(.up)) - 1) / Self.tile
    for row in top...bottom {
      for column in left...right {
        tiles.insert(row * columns + column)
      }
    }
  }
}
