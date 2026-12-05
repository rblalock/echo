import SwiftUI

extension View {
  /// Draws the view in the dark appearance while a visit's picture has the card, whatever the window's appearance.
  ///
  /// - Parameter onStage: Whether the picture has the card.
  /// - Returns: The view.
  func darkOnStage(_ onStage: Bool) -> some View {
    transformEnvironment(\.colorScheme) { scheme in
      if onStage {
        scheme = .dark
      }
    }
  }
}
