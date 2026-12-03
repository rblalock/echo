import SwiftUI

/// A small coloured dot before a state: green sharing or watching, blue controlling, orange waiting.
struct StateDot: View {
  let color: Color
  var side = ControlLayout.dot

  var body: some View {
    Circle()
      .fill(color)
      .frame(width: side, height: side)
      .accessibilityHidden(true)
  }
}
