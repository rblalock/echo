import SwiftUI

/// A glyph button's symbol in its circle: lit under the pointer on ``Motion/hover(_:)``, unless the window is being
/// resized, and firmer while pressed; its ink, ring and fills turn pale on the dark card with the card's ground.
struct GlyphButtonBody: View {
  let configuration: ButtonStyleConfiguration
  let onStage: Bool
  let ringed: Bool
  @State private var isHovered = false
  @Environment(\.hoverPaused) private var hoverPaused
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    configuration.label
      .font(.system(size: MainLayout.glyph))
      .foregroundStyle(onStage ? Palette.glyphOnStage : Palette.glyph)
      .frame(width: MainLayout.toggleSide, height: MainLayout.toggleSide)
      .background(fill, in: Circle())
      .overlay {
        if ringed {
          Circle()
            .strokeBorder(
              onStage ? Palette.toggleStrokeOnStage : Palette.toggleStroke,
              lineWidth: ControlLayout.hairline
            )
        }
      }
      .contentShape(Circle())
      .onHover { isHovered = $0 }
      .animation(configuration.isPressed ? nil : Motion.pressRelease, value: configuration.isPressed)
      .animation(Motion.hover(isLit), value: isLit)
      .animation(reduceMotion ? Motion.reduced : Motion.headerInk, value: onStage)
  }

  private var fill: Color {
    if configuration.isPressed {
      return onStage ? Palette.controlPressedOnStage : Palette.controlPressed
    }
    guard isLit else { return .clear }
    return onStage ? Palette.glyphHoverOnStage : Palette.glyphHover
  }

  private var isLit: Bool {
    isHovered && !hoverPaused
  }
}
