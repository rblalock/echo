import SwiftUI

/// The menu bar panel's sizes.
public enum PanelLayout {
  /// Its width.
  public static let width: CGFloat = 300
  /// Its gap below the menu bar.
  public static let below: CGFloat = 6
  // Two lines, as in a macOS menu: every text and icon starts on one, the row padding in; a lit row's edges and the
  // dividers sit on the other, at the inset, so the highlight lines up with them. The highlight's corners are the
  // panel's less the inset, so the two curves run parallel.
  static let inset: CGFloat = 6
  static let rowPadding: CGFloat = 10
  static let row: CGFloat = 44
  static let menuRow: CGFloat = 28
  static let icon: CGFloat = 15
  static let sectionGap: CGFloat = 6
  static let headerPadding: CGFloat = 8
  /// The panel fully in, as its opening motion ends.
  static let opened = 1.0
  /// How far the panel grows from as it opens.
  static let openingScale = 0.97
  /// How far a row coming in travels.
  static let rowEntrance: CGFloat = -4
  static let rowGap: CGFloat = 10
  static let shortcutTracking: CGFloat = 0.5
}
