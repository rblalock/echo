import SwiftUI

/// One section's page on Settings' card, in its centred column, scrolling when it doesn't fit. A page not shown stays
/// laid out at the card's width beside the sidebar, unseen, under the one shown and out of reach of the pointer, the
/// keyboard and VoiceOver; shown, it comes at once, its controls with no fade.
struct SettingsPageScroll: View {
  let page: SettingsPage
  let isShown: Bool
  let send: (SettingsEvent) -> Void

  var body: some View {
    ScrollView {
      SettingsPageView(page: page, send: send)
        .frame(maxWidth: SettingsLayout.column)
        .padding(SettingsLayout.columnInset)
        .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .frame(width: isShown ? nil : SettingsLayout.restingCard)
    .opacity(isShown ? 1 : 0)
    .allowsHitTesting(isShown)
    .disabled(!isShown)
    .accessibilityHidden(!isShown)
    .transaction(value: isShown) { $0.disablesAnimations = true }
    // On top of the others, so the pointer and the scroll wheel reach the page seen.
    .zIndex(isShown ? 1 : 0)
  }
}

#if DEBUG
  #Preview("Shown") {
    SettingsPageScroll(page: PreviewStates.settingsHome.pages[0], isShown: true) { _ in }
      .frame(width: SettingsLayout.restingCard, height: SettingsLayout.size.height)
      .background(Palette.card)
  }
#endif
