import SwiftUI

extension ViewerBadge.Tone {
  /// The badge's fill.
  var fill: Color {
    switch self {
    case .ended: Palette.badge
    case .waiting: Palette.waiting
    case .ready: Palette.live
    }
  }

  /// The badge's symbol, chosen to read on its fill.
  var ink: Color {
    switch self {
    case .waiting: Palette.onWaiting
    case .ended, .ready: Palette.onAccent
    }
  }
}
