import SwiftUI

extension View {
  /// Sets the view on a window's card (``CardFace``).
  ///
  /// - Parameters:
  ///   - isOnStage: Whether a visit's picture has the card, which darkens it.
  ///   - radius: The card's corner.
  ///   - edge: How much of its hairline edge shows.
  /// - Returns: The view on the card.
  func cardFace(isOnStage: Bool = false, radius: CGFloat = WindowChrome.cardRadius, edge: CGFloat = 1) -> some View {
    modifier(CardFace(isOnStage: isOnStage, radius: radius, edge: edge))
  }
}
