import SwiftUI

extension PanelMac.Dot {
  /// The dot's colour, as the palette colours its meaning.
  var color: Color {
    switch self {
    case .live: Palette.live
    case .caution: Palette.waiting
    case .open: Palette.acting
    }
  }
}
