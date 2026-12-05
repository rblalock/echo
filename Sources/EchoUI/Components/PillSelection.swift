import SwiftUI

/// The selection a sidebar row stands on: a raised white capsule with a fine rim in light, a faint fill in dark.
struct PillSelection: View {
  var body: some View {
    Capsule()
      .fill(Palette.selection)
      .overlay {
        Capsule()
          .strokeBorder(Palette.selectionStroke, lineWidth: ControlLayout.hairline)
      }
      .elevation(.selection)
  }
}

#if DEBUG
  #Preview("Light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        PillSelection()
          .frame(width: PreviewStates.rowWidth, height: MainLayout.rowHeight)
          .padding(Spacing.l)
          .background(Palette.groundRecessed)
          .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
