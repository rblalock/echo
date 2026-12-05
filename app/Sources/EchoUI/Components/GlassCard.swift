import SwiftUI

extension View {
  /// Liquid Glass behind small chrome: the panel, the prompt, the banner and the switch prompt. Over the picture only
  /// for the switch prompt, which asks before the picture goes.
  ///
  /// - Parameter radius: The card's corner radius.
  /// - Returns: The view on glass.
  func glassCard(radius: CGFloat) -> some View {
    glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
  }
}
