import EchoWire
import Foundation

/// Where the main window goes as it leaves full screen with a picture, decided in this one place: the frame it had
/// before full screen, kept on the screen, unless the picture at Fit has another shape than that frame's, when it
/// takes the picture's shape round it. With no picture there is nothing to fit, and the frame from before a visit is
/// ``WindowFrames``'s to give back.
enum WindowHome {
  /// The window's frame once it has left full screen.
  ///
  /// - Parameters:
  ///   - given: The frame from before full screen.
  ///   - visible: The visible frame of the screen the window leaves to.
  ///   - display: The display on the stage at Fit, if a picture shows there at Fit.
  /// - Returns: The frame to go to.
  static func frame(given: CGRect, visible: CGRect, display: DisplayInfo?) -> CGRect {
    guard let display, let shape = WindowShape(display: display), !shape.fits(given.size) else {
      return kept(given, on: visible)
    }
    return shape.frame(for: display, around: given, within: visible)
  }

  // `frame` moved as little as keeps it on the screen, as when the screen it was on is gone.
  private static func kept(_ frame: CGRect, on visible: CGRect) -> CGRect {
    let x = min(max(frame.minX, visible.minX), max(visible.maxX - frame.width, visible.minX))
    let y = min(max(frame.minY, visible.minY), max(visible.maxY - frame.height, visible.minY))
    return CGRect(origin: CGPoint(x: x, y: y), size: frame.size)
  }
}
