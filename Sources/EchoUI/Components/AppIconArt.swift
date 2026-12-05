import SwiftUI

/// The app icon: Echo in ink on a white tile, drawn at any size so the icon file and Settings' About share it.
public struct AppIconArt: View {
  let side: CGFloat

  /// Creates the art.
  ///
  /// - Parameter side: The tile's side in points.
  public init(side: CGFloat) {
    self.side = side
  }

  /// The tile and the mark.
  public var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: side * AppIconLayout.cornerShare, style: .continuous)
        .fill(
          LinearGradient(
            colors: [AppIconLayout.tileTop, AppIconLayout.tileBottom],
            startPoint: .top,
            endPoint: .bottom
          )
        )
        .overlay(
          RoundedRectangle(cornerRadius: side * AppIconLayout.cornerShare, style: .continuous)
            .strokeBorder(
              AppIconLayout.tileEdge,
              lineWidth: max(side * AppIconLayout.edgeShare, AppIconLayout.thinnestEdge)
            )
        )
      EchoMark(active: false)
        .foregroundStyle(AppIconLayout.ink)
    }
    .frame(width: side, height: side)
  }
}

#if DEBUG
  #Preview("Icon") {
    AppIconArt(side: 128)
      .padding()
  }
#endif
