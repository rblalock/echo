import SwiftUI

extension EnvironmentValues {
  /// Whether the pointer's highlights wait, as while the window is being resized, so rows passing under a still pointer
  /// never flicker; they light again once it is let go, if the pointer is still over them.
  @Entry var hoverPaused = false
}
