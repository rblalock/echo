import SwiftUI

/// One icon to choose, on a tile that stands on the sidebar's selection while it is the one chosen. VoiceOver and the
/// pointer's help name the Mac it draws.
struct IconChoice: View {
  let symbol: String
  let name: String
  let isSelected: Bool
  let choose: () -> Void

  var body: some View {
    Button(action: choose) {
      Image(systemName: symbol)
        .font(.system(size: EditorLayout.choiceIcon))
        .foregroundStyle(ink)
        .frame(width: EditorLayout.choice, height: EditorLayout.choice)
    }
    .buttonStyle(PillRowStyle(isSelected: isSelected, outline: RoundedRectangle(cornerRadius: Radius.tile)))
    .help(name)
    .accessibilityLabel(name)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  // Not `.secondary`, which turns vibrant on glass and takes the colour of what is behind.
  private var ink: Color {
    isSelected ? .primary : Palette.device
  }
}

#if DEBUG
  #Preview("Chosen and not, light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        HStack(spacing: EditorLayout.choiceGap) {
          ForEach(PreviewStates.editorNamed.choices) { choice in
            IconChoice(symbol: choice.icon.symbol, name: choice.name, isSelected: choice.isSelected) {}
          }
        }
        .padding(Spacing.l)
        .background(Palette.groundRecessed)
        .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
