import SwiftUI

/// A pill row's label on its capsule, or its shape. The selection moves to another row at once, never fading or
/// travelling between them; the pointer's fill comes and goes on ``Motion/hover(_:)`` and waits while the window is
/// being resized; the pressed fill lands at once, eases back on ``Motion/pressRelease``, and gives way to the selection
/// at once.
struct PillRowBody<Outline: InsettableShape>: View {
  let configuration: ButtonStyleConfiguration
  let isSelected: Bool
  let outline: Outline
  @State private var isHovered = false
  @Environment(\.hoverPaused) private var hoverPaused

  var body: some View {
    configuration.label
      .contentShape(outline)
      .background { highlight }
      .onHover { isHovered = $0 }
      .animation(configuration.isPressed ? nil : Motion.pressRelease, value: configuration.isPressed)
      .animation(Motion.hover(isLit), value: isLit)
  }

  private var highlight: some View {
    ZStack {
      if isSelected {
        PillSelection(outline: outline)
      } else {
        outline
          .fill(fill)
      }
    }
    .transaction(value: isSelected) { $0.animation = nil }
  }

  private var fill: Color {
    if configuration.isPressed {
      return Palette.controlPressed
    }
    return isLit ? Palette.rowHover : .clear
  }

  private var isLit: Bool {
    isHovered && !hoverPaused
  }
}
