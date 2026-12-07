import EchoUI
import Foundation

/// Where a corner card stands: in the bottom-trailing corner of what it stands on, ``CornerCardLayout/inset`` in from
/// both edges, as large as its words need up to the room left it, so no edge of the picture, the card or the window
/// ever cuts it off.
enum CornerCardPlace {
  /// The area the main window's card stands in: the window, or above the picture's card where the two would meet, so
  /// the two never cover each other.
  ///
  /// - Parameters:
  ///   - window: The window's content, in a view whose origin is at its bottom left.
  ///   - file: The picture's card, in the same view, if one shows.
  /// - Returns: The area.
  static func area(in window: CGRect, above file: CGRect?) -> CGRect {
    guard let file, window.intersects(file) else { return window }
    let right = min(window.maxX, file.maxX + CornerCardLayout.inset)
    let bottom = min(window.maxY, file.maxY)
    return CGRect(x: window.minX, y: bottom, width: right - window.minX, height: window.maxY - bottom)
  }

  /// The most room the card has on a picture standing in `area`: the picture less the inset on every side, and no wider
  /// than the card's widest (``CornerCardLayout/width``), past which its words wrap.
  ///
  /// - Parameter area: The picture's visible frame.
  /// - Returns: The room, empty on a picture smaller than its insets.
  static func room(in area: CGRect) -> CGSize {
    let inset = CornerCardLayout.inset
    return CGSize(
      width: min(max(area.width - inset * 2, .zero), CornerCardLayout.width),
      height: max(area.height - inset * 2, .zero)
    )
  }

  /// The card's frame on a picture standing in `area`.
  ///
  /// - Parameters:
  ///   - size: The size the card's words ask for in ``room(in:)``.
  ///   - area: The picture's visible frame, in a view whose origin is at its bottom left, as an AppKit view's is.
  /// - Returns: The frame, in whole points so its words draw sharp, and never larger than the room whatever was asked.
  static func frame(size: CGSize, in area: CGRect) -> CGRect {
    let inset = CornerCardLayout.inset
    let room = room(in: area)
    let width = min(size.width.rounded(.up), room.width)
    let height = min(size.height.rounded(.up), room.height)
    return CGRect(x: area.maxX - inset - width, y: area.minY + inset, width: width, height: height)
  }

  /// The room's frame on a picture standing in `area`: its bottom-trailing corner ``CornerCardLayout/inset`` in from
  /// the area's, where the card sits whatever its size, so it changes shape from that corner.
  ///
  /// - Parameter area: The picture's visible frame, in a view whose origin is at its bottom left.
  /// - Returns: The frame, in whole points.
  static func roomFrame(in area: CGRect) -> CGRect {
    let inset = CornerCardLayout.inset
    let room = room(in: area)
    return CGRect(x: area.maxX - inset - room.width, y: area.minY + inset, width: room.width, height: room.height)
  }
}
