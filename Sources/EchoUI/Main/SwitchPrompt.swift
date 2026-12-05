import SwiftUI

/// The question asked before leaving the Mac shown for another, on a glass card over the dimmed stage: Stay, which
/// Esc answers, or Switch, which Return answers.
struct SwitchPrompt: View {
  let prompt: SwitchPromptState
  let send: (MainEvent) -> Void

  var body: some View {
    VStack(spacing: MainLayout.promptGap) {
      Text(prompt.title)
        .font(Typography.promptTitle)
        .accessibilityAddTraits(.isHeader)
      Text(prompt.line)
        .font(Typography.small)
        .lineSpacing(Typography.captionLeading)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: MainLayout.promptButtonGap) {
        Button {
          send(.stay)
        } label: {
          Text(prompt.stay)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.capsule(.quiet, .large, fills: true))
        Button {
          send(.confirmSwitch)
        } label: {
          Text(prompt.confirm)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.capsule(.quietDefault, .large, fills: true))
        .keyboardShortcut(.defaultAction)
      }
    }
    .multilineTextAlignment(.center)
    .padding(MainLayout.promptPadding)
    .frame(width: MainLayout.promptWidth)
    .glassCard(radius: MainLayout.promptRadius)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(prompt.title)
    .accessibilityAddTraits(.isModal)
  }
}

#if DEBUG
  #Preview("Over the picture") {
    SwitchPrompt(prompt: PreviewStates.switchPrompt) { _ in }
      .padding(.top, MainLayout.promptTop)
      .frame(width: 640, height: 400, alignment: .top)
      .background {
        ZStack {
          PreviewStates.wallpaper
          Palette.scrim
        }
      }
  }

  #Preview("Over the picture, dark") {
    SwitchPrompt(prompt: PreviewStates.switchPrompt) { _ in }
      .padding(.top, MainLayout.promptTop)
      .frame(width: 640, height: 400, alignment: .top)
      .background {
        ZStack {
          PreviewStates.wallpaper
          Palette.scrim
        }
      }
      .preferredColorScheme(.dark)
  }
#endif
