import SwiftUI

/// A ``FormRow`` that ends in macOS's own switch.
struct SwitchRow: View {
  let row: SwitchRowState
  let set: (Bool) -> Void

  var body: some View {
    FormRow(symbol: row.symbol, title: row.title, detail: row.detail) {
      Toggle(row.title, isOn: Binding(get: { row.isOn }, set: { set($0) }))
        .toggleStyle(.switch)
        .controlSize(.small)
        .labelsHidden()
    }
  }
}

#if DEBUG
  #Preview("On and off, on the card") {
    FormGroup(look: .card) {
      SwitchRow(row: PreviewStates.settingsSharing.share) { _ in }
      SwitchRow(row: PreviewStates.settingsPicture.showStats) { _ in }
    }
    .padding()
    .frame(width: SettingsLayout.column)
    .background(Palette.card)
  }
#endif
