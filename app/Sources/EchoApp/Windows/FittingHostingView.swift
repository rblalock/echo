import SwiftUI

/// SwiftUI content whose window takes its size from it. Asking the content's size straight after a change, as reading
/// `fittingSize` or a constraint on its intrinsic size does, makes SwiftUI apply the change inside that measurement,
/// where views coming and going skip their transitions. So a window shown measures only once SwiftUI has laid the
/// change out itself, and hears of a new size through ``resized``, in time to follow the content's own motion.
class FittingHostingView<Content: View>: NSHostingView<Content> {
  /// Called with the content's new size once SwiftUI has laid out a change to it, from this view's layout.
  var resized: (NSSize) -> Void = { _ in }
  // The size last measured, by the window or here, so only a change is reported.
  private var measured: NSSize?

  override var fittingSize: NSSize {
    let size = super.fittingSize
    measured = size
    return size
  }

  /// The window's content view: this view held at its top, as tall as the tallest screen, so the window shows as much
  /// of it as its size takes. Laid out in room smaller than itself, as in a window still at its old height, a view
  /// coming in would drift down from above while the window catches up; here it always has room to change in place.
  ///
  /// - Returns: The view to make the window's content.
  func pinnedToTop() -> NSView {
    let holder = NSView()
    let heights = NSScreen.screens.map(\.frame.height)
    let height = heights.max() ?? 0
    frame = NSRect(x: 0, y: -height, width: 0, height: height)
    autoresizingMask = [.width, .minYMargin]
    holder.addSubview(self)
    return holder
  }

  override func layout() {
    super.layout()
    // Read after SwiftUI's own layout, which has applied any change by now.
    let size = intrinsicContentSize
    guard size.width > 0, size.height > 0 else {
      return
    }
    if let measured, !Rounding.differs(measured.width, size.width), !Rounding.differs(measured.height, size.height) {
      return
    }
    measured = size
    // At once, so the window sets off with the content: this view keeps its own height whatever the window's, so
    // resizing the window from here lays nothing out again.
    resized(size)
  }
}
