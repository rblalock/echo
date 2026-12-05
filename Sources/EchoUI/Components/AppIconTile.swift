import SwiftUI

/// The app icon as an icon file draws it: the tile on macOS's icon grid, with its margin and shadow.
public struct AppIconTile: View {
  let side: CGFloat

  /// Creates the icon.
  ///
  /// - Parameter side: The icon file's side in pixels.
  public init(side: CGFloat) {
    self.side = side
  }

  /// The tile, its margin and its shadow.
  public var body: some View {
    AppIconArt(side: side * AppIconLayout.tileShare)
      .shadow(
        color: .black.opacity(AppIconLayout.shadowOpacity),
        radius: side * AppIconLayout.shadowRadiusShare,
        y: side * AppIconLayout.shadowDropShare
      )
      .frame(width: side, height: side)
  }
}

#if DEBUG
  #Preview("Icon file, 256 px") {
    AppIconTile(side: 256)
      .frame(width: 256, height: 256)
  }
#endif
