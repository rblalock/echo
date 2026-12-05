import SwiftUI

/// How far a surface stands off the ground, drawn as a shadow. A SwiftUI shadow's radius spreads about twice as far as
/// the blur a design names with the same number, so each radius is half the blur it matches.
enum Elevation {
  /// A row's selection, raised off the sidebar's ground: 0 1 4, in light only.
  case selection
  /// The sidebar shown over the card: 0 14 28.
  case raised

  var color: Color {
    switch self {
    case .selection: Palette.selectionShadow
    case .raised: Palette.raisedShadow
    }
  }

  var radius: CGFloat {
    switch self {
    case .selection: 2
    case .raised: 14
    }
  }

  var y: CGFloat {
    switch self {
    case .selection: 1
    case .raised: 14
    }
  }
}
