import SwiftUI

/// The ground and hairline edge of a window's card, as the main window and Settings draw it: its ground darkens while a
/// visit's picture has it, and its edge shows as much as the window's chrome does.
struct CardFace: ViewModifier {
  /// Whether a visit's picture has the card.
  let isOnStage: Bool
  /// The card's corner.
  let radius: CGFloat
  /// How much of the edge shows.
  let edge: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .background {
        shape
          .fill(isOnStage ? Palette.cardOnStage : Palette.card)
          .animation(reduceMotion ? Motion.reduced : Motion.cardGround, value: isOnStage)
      }
      .overlay {
        shape
          .strokeBorder(isOnStage ? Palette.cardStrokeOnStage : Palette.cardStroke, lineWidth: ControlLayout.hairline)
          .opacity(edge)
          .allowsHitTesting(false)
      }
  }

  private var shape: RoundedRectangle {
    RoundedRectangle(cornerRadius: radius, style: .continuous)
  }
}
