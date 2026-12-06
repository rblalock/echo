import SwiftUI

/// About: the app's icon, its name and version, and the note, centred.
struct AboutPage: View {
  let state: AboutPageState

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
    }
    .frame(maxWidth: .infinity)
    .padding(.top, SettingsLayout.aboutTop)
  }
}

#if DEBUG
  #Preview("About, light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        AboutPage(state: PreviewStates.settingsAbout)
          .padding(SettingsLayout.columnInset)
          .frame(width: SettingsLayout.column)
          .background(Palette.card)
          .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
