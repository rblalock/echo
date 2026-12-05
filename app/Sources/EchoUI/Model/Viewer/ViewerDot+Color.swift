import SwiftUI

extension ViewerDot {
  /// The dot's colour, as the palette colours its meaning.
  var color: Color {
    switch self {
    case .live: Palette.live
    case .acting: Palette.acting
    case .waiting: Palette.waiting
    case .resting: Palette.resting
    }
  }
}
