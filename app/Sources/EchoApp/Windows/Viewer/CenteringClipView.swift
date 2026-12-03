import AppKit

/// A clip view that keeps a picture smaller than it in the middle, as at 100% on a larger screen, rather than at the
/// bottom left.
final class CenteringClipView: NSClipView {
  override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
    var bounds = super.constrainBoundsRect(proposedBounds)
    guard let document = documentView?.frame else {
      return bounds
    }
    if bounds.width > document.width {
      bounds.origin.x = (document.width - bounds.width) / 2
    }
    if bounds.height > document.height {
      bounds.origin.y = (document.height - bounds.height) / 2
    }
    return bounds
  }
}
