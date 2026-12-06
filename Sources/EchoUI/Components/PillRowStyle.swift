import SwiftUI

/// A sidebar row as a button, on a capsule, or a choice on a shape of its own, such as an icon's tile: the selection
/// under the one chosen, a faint fill under the pointer and a firmer one while pressed, with no border and no scale, so
/// it stays where it is. It owns only the highlight; the label sets its own width, insets and height.
struct PillRowStyle<Outline: InsettableShape>: ButtonStyle {
  /// Whether it is the one chosen.
  var isSelected = false
  /// The shape the highlight takes.
  var outline: Outline

  func makeBody(configuration: Configuration) -> some View {
    PillRowBody(configuration: configuration, isSelected: isSelected, outline: outline)
  }
}

extension PillRowStyle where Outline == Capsule {
  /// A sidebar row's, on a capsule.
  ///
  /// - Parameter isSelected: Whether the row is the one chosen.
  init(isSelected: Bool = false) {
    self.init(isSelected: isSelected, outline: Capsule())
  }
}

#if DEBUG
  #Preview("At rest, selected, light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        VStack(spacing: MainLayout.rowGap) {
          ForEach([false, true], id: \.self) { selected in
            Button {
            } label: {
              Text(verbatim: selected ? "Selected" : "Under the pointer or pressed")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, MainLayout.rowInset)
                .frame(height: MainLayout.rowHeight)
            }
            .buttonStyle(PillRowStyle(isSelected: selected))
          }
        }
        .padding(MainLayout.sidebarInset)
        .frame(width: MainLayout.sidebarWidth)
        .background(Palette.groundRecessed)
        .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
