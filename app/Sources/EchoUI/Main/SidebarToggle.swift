import SwiftUI

/// The sidebar toggle a gap after the window buttons: a symbol alone in a ringed circle. Whoever shows it places it, so
/// it never moves as the sidebar hides or shows and can be pressed again where it was; its ink turns pale on a dark
/// ground.
struct SidebarToggle: View {
  let state: SidebarState
  /// Whether the sidebar shows now, beside the card or over it.
  let shown: Bool
  /// Whether it stands on a dark ground.
  let onStage: Bool
  let send: (MainEvent) -> Void

  var body: some View {
    Button {
      send(.toggleSidebar)
    } label: {
      Image(systemName: "sidebar.left")
    }
    .buttonStyle(GlyphButtonStyle(onStage: onStage, ringed: true))
    .help(state.toggleHelp(shown: shown))
    .accessibilityLabel(state.toggleName(shown: shown))
  }
}

#if DEBUG
  #Preview("On the ground and on the dark card") {
    HStack(spacing: 0) {
      SidebarToggle(
        state: PreviewStates.sidebarHome,
        shown: true,
        onStage: false
      ) { _ in }
      .padding(Spacing.m)
      .background(Palette.groundRecessed)
      SidebarToggle(
        state: PreviewStates.sidebarHome,
        shown: false,
        onStage: true
      ) { _ in }
      .padding(Spacing.m)
      .background(Palette.cardOnStage)
    }
  }

  #Preview("On the ground, dark") {
    SidebarToggle(
      state: PreviewStates.sidebarHome,
      shown: true,
      onStage: false
    ) { _ in }
    .padding(Spacing.m)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
