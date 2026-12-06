import SwiftUI

/// Settings' card beside the sidebar, inset from the window's trailing and bottom edges as the main window's is, under
/// the title band's words. Every section's page stays on it, kept laid out, and the chosen one shows: turning to
/// another section only swaps which is seen, at once, and each keeps where it was scrolled.
struct SettingsCard: View {
  let state: SettingsState
  let slide: SidebarSlide
  let send: (SettingsEvent) -> Void

  var body: some View {
    VStack(spacing: .zero) {
      SettingsHeader(title: state.title, section: state.sectionTitle, leading: leading, hold: hold)
      ZStack {
        ForEach(state.pages, id: \.section) { page in
          SettingsPageScroll(page: page, isShown: page.section == state.sidebar.selected, send: send)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: WindowChrome.cardRadius, style: .continuous))
      .cardFace()
    }
    .padding([.trailing, .bottom], WindowChrome.cardInset)
  }

  private var leading: CGFloat {
    MainLayout.headerLeading(mode: slide.drawn, buttons: state.windowButtons, stageTakesScreen: false)
  }

  private var hold: CGFloat {
    slide.wordsHold {
      MainLayout.headerLeading(mode: $0, buttons: state.windowButtons, stageTakesScreen: false)
    }
  }
}

#if DEBUG
  #Preview("Sharing, beside the sidebar") {
    SettingsCard(state: PreviewStates.settingsHome, slide: SidebarSlide(.shown)) { _ in }
      .frame(width: SettingsLayout.size.width - MainLayout.sidebarWidth, height: SettingsLayout.size.height)
      .background(Palette.groundRecessed)
  }
#endif
