import AppKit

extension NSWindow {
  /// Where the window buttons end, measured from the window's top-leading corner: their trailing edge and their middle,
  /// which a sidebar's toggle stands a gap after, level with them. Their size and place differ between macOS versions
  /// and with the toolbar's style; nil while the window has no buttons.
  var buttonsEnd: CGPoint? {
    guard let zoom = standardWindowButton(.zoomButton) else {
      return nil
    }
    let place = zoom.convert(zoom.bounds, to: nil)
    return CGPoint(x: place.maxX, y: frame.height - place.midY)
  }
}
