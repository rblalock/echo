import SwiftUI

/// The app icon's proportions and colours, as shares of its side.
enum AppIconLayout {
  /// The tile's corner radius.
  static let cornerShare: CGFloat = 0.2237
  /// The tile's hairline.
  static let edgeShare: CGFloat = 0.004
  /// The thinnest the hairline gets at small sizes.
  static let thinnestEdge: CGFloat = 0.5
  /// The tile's top.
  static let tileTop = Color(hex: 0xFFFFFF)
  /// The tile's bottom.
  static let tileBottom = Color(hex: 0xF2F2F4)
  /// The tile's hairline.
  static let tileEdge = Color.black.opacity(0.06)
  /// The mark.
  static let ink = Color(hex: 0x121319)
  /// The tile's share of an icon file's square: macOS draws icons on a grid with a margin around the tile.
  static let tileShare: CGFloat = 824.0 / 1024.0
  /// The tile's shadow in an icon file.
  static let shadowOpacity = 0.18
  /// The shadow's blur, as a share of the icon file's side.
  static let shadowRadiusShare: CGFloat = 0.012
  /// The shadow's drop, as a share of the icon file's side.
  static let shadowDropShare: CGFloat = 0.008
}
