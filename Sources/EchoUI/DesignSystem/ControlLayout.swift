import SwiftUI

/// The shared components' sizes: tiles, rows, buttons, dots, chips and key caps.
enum ControlLayout {
  static let tile: CGFloat = 28
  /// A Mac's row, as the panel and the sidebar both draw it: its height, its inset, the gap after its tile, and the
  /// symbol in the tile.
  static let macRow: CGFloat = 44
  static let macRowInset: CGFloat = 10
  static let macRowGap: CGFloat = 10
  static let macRowIcon: CGFloat = 15
  static let tileIcon: CGFloat = 15
  static let formTileIcon: CGFloat = 16
  static let rowHeight: CGFloat = 56
  /// A warning row's symbol, drawn 16 pt wide.
  static let warningSymbol: CGFloat = 13
  static let hairline: CGFloat = 0.5
  static let smallButton: CGFloat = 24
  static let largeButton: CGFloat = 28
  static let largeButtonPadding: CGFloat = 18
  /// A page's main action, such as opening the Mac it shows: its height, its words' inset, and the least it spreads.
  static let pageButton: CGFloat = 38
  static let pageButtonPadding: CGFloat = 24
  static let pageButtonMinWidth: CGFloat = 180
  static let buttonShadow = 0.06
  static let buttonShadowRadius: CGFloat = 0.75
  /// How far a control's shadow falls.
  static let shadowDrop: CGFloat = 1
  static let pressedDarken = -0.08
  static let disabled = 0.4
  static let onIcon: CGFloat = 12
  static let dot: CGFloat = 6
  static let statusDot: CGFloat = 7
  static let dotGap: CGFloat = 5
  static let segmentGap: CGFloat = 6
  /// A segment in a header control, and the round buttons beside it: the capsule less its inner inset.
  static let segment = ViewerLayout.control - Spacing.xxs * 2
  /// The raised segment's shadow.
  static let segmentShadow = 0.14
  static let chip: CGFloat = 32
  static let noteChip: CGFloat = 28
  static let chipPadding: CGFloat = 14
  static let keyCap: CGFloat = 18
  static let keyCapPadding: CGFloat = 6
  static let keyCapRadius: CGFloat = 5
  static let keyTracking: CGFloat = 0.6
}
