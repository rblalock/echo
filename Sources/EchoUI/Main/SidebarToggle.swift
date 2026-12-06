import SwiftUI

/// The sidebar toggle a gap after the window buttons: a symbol alone in a ringed circle. Whoever shows it places it, so
/// it never moves as the sidebar hides or shows and can be pressed again where it was; its ink turns pale on a dark
/// ground.
struct SidebarToggle: View {
  let words: SidebarToggleState
  /// Whether the sidebar shows now, beside the card or over it.
  let shown: Bool
  /// Whether it stands on a dark ground.
  let onStage: Bool
  let toggle: () -> Void

  var body: some View {
    Button(action: toggle) {
      Image(systemName: "sidebar.left")
    }
    .buttonStyle(GlyphButtonStyle(onStage: onStage, ringed: true))
    .help(words.help(shown: shown))
    .accessibilityLabel(words.name(shown: shown))
  }
}

#if DEBUG
  #Preview("On the ground and on the dark card") {
    HStack(spacing: 0) {
      SidebarToggle(words: PreviewStates.sidebarToggle, shown: true, onStage: false) {}
        .padding(Spacing.m)
        .background(Palette.groundRecessed)
      SidebarToggle(words: PreviewStates.sidebarToggle, shown: false, onStage: true) {}
        .padding(Spacing.m)
        .background(Palette.cardOnStage)
    }
  }

  #Preview("On the ground, dark") {
    SidebarToggle(words: PreviewStates.sidebarToggle, shown: true, onStage: false) {}
      .padding(Spacing.m)
      .background(Palette.groundRecessed)
      .preferredColorScheme(.dark)
  }
#endif
