import SwiftUI

extension View {
  /// Drawn from the top of a window that takes its size from it: as the window follows a change of height in step with
  /// the content, the content stays put rather than centring in a window still at its old size.
  ///
  /// - Returns: The view, at the top of what holds it.
  func topOfWindow() -> some View {
    frame(maxHeight: .infinity, alignment: .top)
  }
}
