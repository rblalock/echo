import SwiftUI

/// The whole sidebar shown over the card, as the toggle shows it while a Mac's picture is on the card or the window is
/// too narrow for it beside the card: on the window's solid ground, raised off the card by its shadow.
struct SidebarOverlay: View {
  let state: SidebarState
  let send: (MainEvent) -> Void

  var body: some View {
    Sidebar(state: state, send: send)
      .frame(maxHeight: .infinity)
      .background {
        Rectangle()
          .fill(Palette.groundRecessed)
          .elevation(.raised)
      }
  }
}

#if DEBUG
  #Preview("Over the dark card") {
    SidebarOverlay(state: PreviewStates.sidebarVisiting) { _ in }
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(width: PreviewStates.mainSize.width / 2, height: PreviewStates.mainSize.height)
      .background(Palette.cardOnStage)
  }

  #Preview("Over the dark card, dark") {
    SidebarOverlay(state: PreviewStates.sidebarVisiting) { _ in }
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(width: PreviewStates.mainSize.width / 2, height: PreviewStates.mainSize.height)
      .background(Palette.cardOnStage)
      .preferredColorScheme(.dark)
  }
#endif
