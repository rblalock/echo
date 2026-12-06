import SwiftUI

/// The control shortcut, centred on a panel: its keys, what it does, and Change Shortcut…, with Use ⌘Esc beside it
/// once another is chosen. While it waits for a new one, the keys say what to type, lit, the line under them says what
/// it takes or why the last one was refused, and the button cancels. The changes come in one soft step.
struct ShortcutCard: View {
  let state: ShortcutCardState
  let send: (SettingsEvent) -> Void

  var body: some View {
    VStack(spacing: SettingsLayout.keysGap) {
      ShortcutKeys(keys: state.keys, isLit: state.isRecording, label: state.spoken)
      Text(state.title)
        .font(Typography.name)
      if let detail = state.detail {
        Text(detail)
          .font(Typography.cardDetail)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(spacing: Spacing.s) {
        if let reset = state.reset {
          Button(reset) { send(.resetShortcut) }
            .buttonStyle(.capsule(.quiet, .small))
        }
        Button(state.change) { send(.recordShortcut) }
          .buttonStyle(.capsule(.quiet, .small))
      }
    }
    .frame(maxWidth: .infinity)
    .padding(SettingsLayout.keysInset)
    .panelGround()
    .animation(Motion.strong(Motion.crossFade), value: state)
  }
}

#if DEBUG
  #Preview("⌘Esc, recording, and another") {
    VStack(spacing: Spacing.l) {
      ShortcutCard(state: PreviewStates.settingsKeyboard.shortcut) { _ in }
      ShortcutCard(state: PreviewStates.settingsRecording.shortcut) { _ in }
      ShortcutCard(state: PreviewStates.settingsOwnShortcut.shortcut) { _ in }
    }
    .padding()
    .frame(width: SettingsLayout.column)
    .background(Palette.card)
  }
#endif
