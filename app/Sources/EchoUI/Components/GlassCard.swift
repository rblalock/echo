import SwiftUI

extension View {
  /// Liquid Glass behind small chrome: the panel, the prompt and the banner. Never used over the picture.
  ///
  /// - Parameter radius: The card's corner radius.
  /// - Returns: The view on glass.
  func glassCard(radius: CGFloat) -> some View {
    glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
  }
}
