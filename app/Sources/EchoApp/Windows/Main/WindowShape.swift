import EchoUI
import EchoWire
import Foundation

/// The main window in the other Mac's shape: the largest size whose picture has the display's shape, so Fit fills the
/// card with no bars. The green button gives it, a picture of a new shape grows the window to it, and leaving full
/// screen gives it back (``WindowHome``).
struct WindowShape {
  /// The other Mac's display height over its width.
  let ratio: CGFloat
  /// The window's room round the picture: the card's insets, its header and the stage's insets.
  let chrome: CGSize

  /// The largest size within `limit` whose picture has the display's shape.
  ///
  /// - Parameter limit: The most the window may take, as the screen's visible frame.
  /// - Returns: The window's size, in whole points.
  func standard(within limit: CGSize) -> CGSize {
    let room = CGSize(width: limit.width - chrome.width, height: limit.height - chrome.height)
    let width = max(min(room.width, room.height / ratio), .zero)
    return CGSize(width: floor(width + chrome.width), height: floor(width * ratio + chrome.height))
  }

  /// Whether a window of `size` already has the display's shape, its picture within a point of it.
  ///
  /// - Parameter size: The window's size.
  /// - Returns: Whether it has the shape.
  func fits(_ size: CGSize) -> Bool {
    let room = CGSize(width: size.width - chrome.width, height: size.height - chrome.height)
    return abs(room.width * ratio - room.height) <= 1
  }
}

extension WindowShape {
  /// The shape of `display` for the main window, with the room round the picture a window has.
  ///
  /// - Parameter display: The display shown.
  init?(display: DisplayInfo) {
    guard display.pixelWidth > 0, display.pixelHeight > 0, display.pointWidth > 0, display.pointHeight > 0 else {
      return nil
    }
    self.init(ratio: CGFloat(display.pixelHeight) / CGFloat(display.pixelWidth), chrome: MainLayout.pictureChrome)
  }

  /// The window's frame in this shape for `display`: as large as the screen allows but never past the display's own
  /// size, around the middle of `frame` and kept on the screen.
  ///
  /// - Parameters:
  ///   - display: The display shown.
  ///   - frame: The frame it goes round.
  ///   - visible: The screen's visible frame.
  /// - Returns: The frame.
  func frame(for display: DisplayInfo, around frame: CGRect, within visible: CGRect) -> CGRect {
    let limit = CGSize(
      width: min(visible.width, CGFloat(display.pointWidth) + chrome.width),
      height: min(visible.height, CGFloat(display.pointHeight) + chrome.height)
    )
    let size = standard(within: limit)
    let x = min(max(frame.midX - size.width / 2, visible.minX), visible.maxX - size.width)
    let y = min(max(frame.midY - size.height / 2, visible.minY), visible.maxY - size.height)
    return CGRect(origin: CGPoint(x: x, y: y), size: size)
  }
}
