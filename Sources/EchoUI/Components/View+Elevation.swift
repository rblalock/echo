import SwiftUI

extension View {
  /// Lifts the view off its ground by its elevation's shadow.
  ///
  /// - Parameter level: How far it stands off the ground.
  /// - Returns: The view with its shadow.
  func elevation(_ level: Elevation) -> some View {
    shadow(color: level.color, radius: level.radius, y: level.y)
  }
}
