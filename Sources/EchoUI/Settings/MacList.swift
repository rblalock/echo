import SwiftUI

/// One of Macs' lists as a group on the card: each Mac with its icon, its name, a line, and Forget where it can be
/// forgotten; what the list says when it has none; and what it means, under it.
struct MacList: View {
  let list: MacListState
  /// "Forget".
  let forget: String
  /// Receives the Mac Forget was clicked for, which asks before it is forgotten.
  let ask: (RememberedMac) -> Void

  var body: some View {
    FormGroup(title: list.title, footnote: list.footnote, look: .card) {
      if list.macs.isEmpty {
        Text(list.empty)
          .font(Typography.small)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, minHeight: FormLook.card.rowHeight, alignment: .leading)
          .padding(.horizontal, FormLook.card.rowInset.leading)
      }
      ForEach(list.macs) { mac in
        FormRow(symbol: mac.symbol, title: mac.name, detail: mac.detail) {
          if mac.forgetEvent != nil {
            Button(forget) { ask(mac) }
              .buttonStyle(.capsule(.quiet, .small))
          }
        }
      }
    }
  }
}

#if DEBUG
  #Preview("With a Mac, and empty") {
    VStack(spacing: Spacing.l) {
      MacList(list: PreviewStates.settingsMacs.allowed, forget: PreviewStates.settingsMacs.forget) { _ in }
      MacList(list: PreviewStates.settingsNoMacs.allowed, forget: PreviewStates.settingsMacs.forget) { _ in }
    }
    .padding()
    .frame(width: SettingsLayout.column)
    .background(Palette.card)
  }
#endif
