import SwiftUI

/// A section's page in the card's column: its title, large, the line saying what it is for, and its rows.
struct SettingsPageView: View {
  let page: SettingsPage
  let send: (SettingsEvent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: SettingsLayout.partGap) {
      VStack(alignment: .leading, spacing: SettingsLayout.leadGap) {
        Text(page.title)
          .font(Typography.settingsTitle)
          .accessibilityAddTraits(.isHeader)
        if let lead = page.lead {
          Text(lead)
            .font(Typography.settingsLead)
            .lineSpacing(Typography.settingsLeading)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var content: some View {
    switch page.content {
    case .sharing(let sharing):
      SharingPage(state: sharing, send: send)
    case .macs(let macs):
      MacsPage(state: macs, send: send)
    case .picture(let picture):
      PicturePage(state: picture, send: send)
    case .keyboard(let keyboard):
      KeyboardPage(state: keyboard, send: send)
    case .about(let about):
      AboutPage(state: about, send: send)
    }
  }
}

#if DEBUG
  #Preview("Every section's page") {
    ScrollView {
      VStack(spacing: Spacing.xxxl) {
        ForEach(PreviewStates.settingsHome.pages, id: \.section) { page in
          SettingsPageView(page: page) { _ in }
        }
      }
      .padding(SettingsLayout.columnInset)
    }
    .frame(width: SettingsLayout.column, height: SettingsLayout.size.height)
    .background(Palette.card)
  }
#endif
