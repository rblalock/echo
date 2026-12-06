import SwiftUI

/// Macs: the Macs allowed to open this one and the ones it opens, each with Forget, which asks first, and the other
/// Macs found. A list changes in one soft step as Macs come, go or are forgotten.
struct MacsPage: View {
  let state: MacsPageState
  let send: (SettingsEvent) -> Void
  // The Mac Forget was clicked for, while its question is up.
  @State private var forgetting: RememberedMac?

  var body: some View {
    VStack(alignment: .leading, spacing: SettingsLayout.partGap) {
      MacList(list: state.allowed, forget: state.forget) { forgetting = $0 }
      MacList(list: state.opened, forget: state.forget) { forgetting = $0 }
      MacList(list: state.others, forget: state.forget) { forgetting = $0 }
    }
    .confirmationDialog(
      forgetting?.forgetQuestion ?? "",
      isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }),
      presenting: forgetting
    ) { mac in
      if let event = mac.forgetEvent {
        Button(state.forget, role: .destructive) { send(event) }
      }
    } message: { mac in
      Text(mac.forgetDetail)
    }
    .animation(Motion.strong(Motion.crossFade), value: state)
  }
}

#if DEBUG
  #Preview("Each list, with Macs") {
    MacsPage(state: PreviewStates.settingsMacs) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
  }

  #Preview("Each list empty, dark") {
    MacsPage(state: PreviewStates.settingsNoMacs) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
      .preferredColorScheme(.dark)
  }
#endif
