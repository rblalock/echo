import Foundation

/// Where the picture stands at Fit: in the display's shape, as large as fits its room, centred, so the viewport has
/// the display's shape and the stream has one pixel for each pixel on the screen, with no bars drawn into it.
enum PictureFit {
  /// The picture's frame in its room.
  ///
  /// - Parameters:
  ///   - display: The display's size, in any unit: only its shape counts.
  ///   - room: The room the picture has.
  /// - Returns: The frame, in whole points; the whole room before the display's shape is known.
  static func frame(display: CGSize, in room: CGSize) -> CGRect {
    guard display.width > 0, display.height > 0, room.width > 0, room.height > 0 else {
      return CGRect(origin: .zero, size: room)
    }
    let scale = min(room.width / display.width, room.height / display.height)
    let width = round(display.width * scale)
    let height = round(display.height * scale)
    return CGRect(
      x: round((room.width - width) / 2),
      y: round((room.height - height) / 2),
      width: width,
      height: height
    )
  }
}
