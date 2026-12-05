import SwiftUI

/// A hosting view that shows its content but never takes a click, so the stats over the picture don't hide the
/// shared Mac's corner from the pointer.
final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }
}
