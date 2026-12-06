import SwiftUI

/// A shortcut drawn as real keys, one cap for each modifier and one for the key, as the keyboard has them; or, while
/// a new one is awaited, what to type, lit in the accent's soft tint. VoiceOver reads it as one shortcut.
struct ShortcutKeys: View {
  /// The caps, such as ⌘ and Esc.
  let keys: [String]
  /// Whether it waits for a new shortcut.
  var isLit = false
  /// What VoiceOver reads for it, such as "⌘Esc".
  let label: String

  var body: some View {
    HStack(spacing: SettingsLayout.keyGap) {
      ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
        cap(key)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .animation(Motion.strong(Motion.crossFade), value: isLit)
  }

  // A symbol reads small beside a word at one size, so a cap of one character is set larger.
  private func cap(_ key: String) -> some View {
    Text(key)
      .font(key.count == 1 ? Typography.keySymbol : Typography.keyWord)
      .padding(.horizontal, SettingsLayout.keyInset)
      .frame(minWidth: SettingsLayout.keyLeast, minHeight: SettingsLayout.keyHeight)
      .background {
        RoundedRectangle(cornerRadius: SettingsLayout.keyRadius, style: .continuous)
          .fill(isLit ? Palette.accentSoft : Palette.card)
          .shadow(color: Palette.groupStroke, radius: 0, y: SettingsLayout.keyEdge)
      }
      .overlay {
        RoundedRectangle(cornerRadius: SettingsLayout.keyRadius, style: .continuous)
          .strokeBorder(Palette.groupStroke, lineWidth: ControlLayout.hairline)
      }
  }
}

#if DEBUG
  #Preview("⌘Esc, another, and waiting") {
    VStack(spacing: Spacing.l) {
      ForEach(
        [PreviewStates.settingsKeyboard, PreviewStates.settingsOwnShortcut, PreviewStates.settingsRecording],
        id: \.shortcut.spoken
      ) {
        page in
        ShortcutKeys(keys: page.shortcut.keys, isLit: page.shortcut.isRecording, label: page.shortcut.spoken)
      }
    }
    .padding(Spacing.xxl)
    .background(Palette.groupOnCard)
  }
#endif
