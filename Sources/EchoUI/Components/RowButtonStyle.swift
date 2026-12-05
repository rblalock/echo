import SwiftUI

/// A row that is a button, as in a menu: lit while the pointer or keyboard is on it, darker while pressed.
struct RowButtonStyle: ButtonStyle {
  let isLit: Bool
  var radius = Radius.row

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .background(
        configuration.isPressed ? Palette.fillPressed : isLit ? Palette.fill : .clear,
        in: RoundedRectangle(cornerRadius: radius)
      )
      .contentShape(RoundedRectangle(cornerRadius: radius))
      // Lights at once, as a menu does, and lets go softly.
      .animation(Motion.strong(isLit ? Motion.lightIn : Motion.lightOut), value: isLit)
      .animation(nil, value: configuration.isPressed)
  }
}
