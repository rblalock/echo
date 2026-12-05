import EchoUI
import Foundation

/// Where the transfer card stands on the picture: in its bottom-trailing corner, ``ViewerLayout/transferBottom`` in
/// from both edges, as large as its words need up to the room the picture leaves it, so no edge of the picture, the
/// card or the window ever cuts it off.
enum TransferChipPlace {
  /// The most room the card has on a picture standing in `area`: the picture less the inset on every side, and no wider
  /// than the card's widest (``ViewerLayout/transferWidth``), past which its words wrap.
  ///
  /// - Parameter area: The picture's visible frame.
  /// - Returns: The room, empty on a picture smaller than its insets.
  static func room(in area: CGRect) -> CGSize {
    let inset = ViewerLayout.transferBottom
    return CGSize(
      width: min(max(area.width - inset * 2, .zero), ViewerLayout.transferWidth),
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
    let inset = ViewerLayout.transferBottom
    let room = room(in: area)
    let width = min(size.width.rounded(.up), room.width)
    let height = min(size.height.rounded(.up), room.height)
    return CGRect(x: area.maxX - inset - width, y: area.minY + inset, width: width, height: height)
  }
}
