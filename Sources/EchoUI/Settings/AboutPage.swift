import SwiftUI

/// About: the app's icon, its name and version, and the note, centred; under them, whether Echo checks for updates.
struct AboutPage: View {
  let state: AboutPageState
  let send: (SettingsEvent) -> Void

  var body: some View {
    VStack(spacing: SettingsLayout.aboutGap) {
      AppIconArt(side: SettingsLayout.aboutIcon)
        .accessibilityHidden(true)
      Text(state.name)
        .font(Typography.aboutTitle)
      Text(state.version)
        .font(Typography.small)
        .foregroundStyle(.secondary)
      Text(state.note)
        .font(Typography.settingsLead)
        .lineSpacing(Typography.settingsLeading)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: SettingsLayout.aboutNote)
        .padding(.top, SettingsLayout.aboutGap)
      if let checksForUpdates = state.checksForUpdates {
        FormGroup(look: .card) {
          SwitchRow(row: checksForUpdates) { send(.checksForUpdates($0)) }
        }
        .padding(.top, SettingsLayout.aboutTop)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.top, SettingsLayout.aboutTop)
  }
}

#if DEBUG
  #Preview("About, light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        AboutPage(state: PreviewStates.settingsAbout) { _ in }
          .padding(SettingsLayout.columnInset)
          .frame(width: SettingsLayout.column)
          .background(Palette.card)
          .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
