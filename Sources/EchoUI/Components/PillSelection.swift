import SwiftUI

/// The selection a sidebar row stands on: a raised white capsule with a fine rim in light, a faint fill in dark; or the
/// same in another shape, under a chosen icon.
struct PillSelection<Outline: InsettableShape>: View {
  var outline: Outline

  var body: some View {
    outline
      .fill(Palette.selection)
      .overlay {
        outline
          .strokeBorder(Palette.selectionStroke, lineWidth: ControlLayout.hairline)
      }
      .elevation(.selection)
  }
}

extension PillSelection where Outline == Capsule {
  /// A sidebar row's, on a capsule.
  init() {
    self.init(outline: Capsule())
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
