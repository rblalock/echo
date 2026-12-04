import CoreGraphics

/// The viewer window's size as the person resizes it, kept in the other Mac's shape under the toolbar so Fit never
/// letterboxes.
///
/// An edge follows the edge moved. A corner follows the nearest size of that shape to the one under the pointer, so
/// the window moves smoothly with it: choosing by whichever edge moved more at each step flipped between the two as a
/// corner went diagonally, and the window jumped back and forth.
struct WindowShape {
  // Less than this is a rounding, not a move.
  private static let slack: CGFloat = 0.5

  /// The other Mac's display height over its width.
  let ratio: CGFloat
  /// The toolbar's height, which the picture sits under.
  let toolbar: CGFloat
  /// The picture's least width.
  let smallest: CGFloat

  /// The window's least size in this shape.
  var least: CGSize {
    sized(smallest)
  }

  /// Whether a live resize step drags a corner: an edge proposes the other length as it is, so a step that changes
  /// both is a corner's. A corner's first step may change one length only; the next changes both, as the shaped size
  /// leaves the pointer.
  ///
  /// - Parameters:
  ///   - proposed: The window size asked for.
  ///   - current: The window's size now.
  /// - Returns: Whether both lengths changed.
  static func dragsCorner(_ proposed: CGSize, from current: CGSize) -> Bool {
    abs(proposed.width - current.width) > slack && abs(proposed.height - current.height) > slack
  }

  /// The size for a proposed one.
  ///
  /// - Parameters:
  ///   - proposed: The window size asked for.
  ///   - current: The window's size now.
  ///   - corner: Whether a corner is being dragged.
  /// - Returns: The size in the display's shape.
  func size(for proposed: CGSize, from current: CGSize, corner: Bool) -> CGSize {
    if corner {
      // The nearest point on the shape's line, so the window moves as little as it can from under the pointer.
      let height = proposed.height - toolbar
      return sized((proposed.width + ratio * height) / (1 + ratio * ratio))
    }
    // An edge keeps the length it was dragged to, unless that is under the least.
    guard abs(proposed.height - current.height) > abs(proposed.width - current.width) else {
      return sized(proposed.width)
    }
    let width = (proposed.height - toolbar) / ratio
    return width < smallest ? sized(smallest) : CGSize(width: width.rounded(), height: proposed.height)
  }

  private func sized(_ width: CGFloat) -> CGSize {
    let least = max(width, smallest)
    let kept = least.rounded()
    let height = kept * ratio + toolbar
    return CGSize(width: kept, height: height.rounded())
  }
}
