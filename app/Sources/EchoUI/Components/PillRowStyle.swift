import SwiftUI

/// A sidebar row as a button, on a capsule: the selection under the row chosen, a faint fill under the pointer and a
/// firmer one while pressed, with no border and no scale, so the row stays where it is. It owns only the highlight;
/// the row's label sets its own width, insets and height.
struct PillRowStyle: ButtonStyle {
  /// Whether the row is the one chosen.
  var isSelected = false

  func makeBody(configuration: Configuration) -> some View {
    PillRowBody(configuration: configuration, isSelected: isSelected)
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
