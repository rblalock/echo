import SwiftUI

/// Picture: how the other Mac's screen shows here.
struct PicturePage: View {
  let state: PicturePageState
  let send: (SettingsEvent) -> Void

  var body: some View {
    FormGroup(title: state.title, look: .card) {
      SwitchRow(row: state.showStats) { send(.showStats($0)) }
    }
  }
}

#if DEBUG
  #Preview("Stats off") {
    PicturePage(state: PreviewStates.settingsPicture) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
  }
#endif
