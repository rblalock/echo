import EchoUI
import SwiftUI

/// The bar's hosting view, which says the height macOS lays the title bar out at in full screen, as it changes.
final class FullScreenBarHosting: NSHostingView<FullScreenBar> {
  /// Called with its height whenever that changes.
  var heightChanged: (CGFloat) -> Void = { _ in }
  private var laidOutHeight: CGFloat?

  override func layout() {
    super.layout()
    let height = bounds.height
    guard height > 0, height != laidOutHeight else {
      return
    }
    laidOutHeight = height
    heightChanged(height)
  }
}
