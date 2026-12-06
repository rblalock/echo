import SwiftUI

/// Keyboard: the control shortcut drawn as keys on a panel of its own, with Change Shortcut…, which records another,
/// and the switch that sends system shortcuts across while controlling.
struct KeyboardPage: View {
  let state: KeyboardPageState
  let send: (SettingsEvent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: SettingsLayout.partGap) {
      ShortcutCard(state: state.shortcut, send: send)
      FormGroup(title: state.title, footnote: state.footnote, look: .card) {
        SwitchRow(row: state.systemShortcuts) { send(.systemShortcuts($0)) }
      }
    }
  }
}

#if DEBUG
  #Preview("⌘Esc") {
    KeyboardPage(state: PreviewStates.settingsKeyboard) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
  }

  #Preview("Recording after a refusal, and another shortcut, dark") {
    VStack(spacing: Spacing.xxl) {
      KeyboardPage(state: PreviewStates.settingsRecording) { _ in }
      KeyboardPage(state: PreviewStates.settingsOwnShortcut) { _ in }
    }
    .padding(SettingsLayout.columnInset)
    .frame(width: SettingsLayout.column)
    .background(Palette.card)
    .preferredColorScheme(.dark)
  }
#endif
