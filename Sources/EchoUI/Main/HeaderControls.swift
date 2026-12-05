import SwiftUI

/// The picture's controls in glass capsules: the display, Watch · Control, Fit · 100%, the stats and full screen, in
/// one glass container so they are drawn in one pass and never sample each other. Narrow, the segments show their icons
/// only, then Fit · 100% and the display give way.
struct HeaderControls: View {
  let state: ViewerChromeState
  /// Bumped when the person clicks the picture while watching: Control bounces once.
  let pulse: Int
  let send: (MainEvent) -> Void

  var body: some View {
    ViewThatFits(in: .horizontal) {
      controls(iconsOnly: false, full: true)
      controls(iconsOnly: true, full: true)
      controls(iconsOnly: true, full: false)
    }
  }

  private func controls(iconsOnly: Bool, full: Bool) -> some View {
    GlassEffectContainer(spacing: MainLayout.controlGap) {
      HStack(spacing: MainLayout.controlGap) {
        if full, let shown = state.shownDisplayName {
          displayMenu(shown)
        }
        SegmentedCapsule(
          label: state.modeLabel,
          items: [
            .init(value: ViewerMode.watching, title: state.watch, symbol: "eye", help: state.watchHelp),
            .init(
              value: ViewerMode.controlling,
              title: state.control,
              symbol: "cursorarrow",
              accent: true,
              help: state.controlHelp
            ),
          ],
          selected: state.chosen,
          iconsOnly: iconsOnly,
          pulse: pulse
        ) { mode in
          send(.viewer(mode == .watching ? .watch : .control))
        }
        .disabled(!state.canControl)
        if full {
          SegmentedCapsule(
            label: state.scaleLabel,
            items: [
              .init(value: ViewerScale.fit, title: state.fit), .init(value: ViewerScale.actual, title: state.actual),
            ],
            selected: state.scale
          ) { send(.viewer(.scale($0))) }
        }
        HStack(spacing: 0) {
          iconButton("waveform.path.ecg", state.stats, selected: state.showsStats) { send(.viewer(.toggleStats)) }
          iconButton(state.fullScreenSymbol, state.fullScreen, selected: false) {
            send(.toggleFullScreen)
          }
        }
        .padding(Spacing.xxs)
        .glassEffect(.regular.interactive(), in: .capsule)
      }
    }
  }

  private func displayMenu(_ shown: String) -> some View {
    Menu {
      // A checkmark on the display shown, as in any menu of choices.
      Picker(
        shown,
        selection: Binding(get: { state.shownDisplay }, set: { send(.viewer(.showDisplay($0))) })
      ) {
        ForEach(Array(state.displays.enumerated()), id: \.offset) { index, name in
          Text(name)
            .tag(index)
        }
      }
      .pickerStyle(.inline)
      .labelsHidden()
    } label: {
      Label(shown, systemImage: "display")
        .font(Typography.callout)
        .padding(.horizontal, Spacing.m)
        .frame(height: ViewerLayout.control)
        .contentShape(Capsule())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .glassEffect(.regular.interactive(), in: .capsule)
    .fixedSize()
  }

  private func iconButton(
    _ symbol: String,
    _ name: String,
    selected: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: ViewerLayout.icon))
        .frame(width: ControlLayout.segment, height: ControlLayout.segment)
        .background(selected ? Palette.segment : .clear, in: Circle())
        .contentShape(Circle())
        // Lit as the stats card fades in, and let go as it fades out.
        .animation(Motion.strong(Motion.crossFade), value: selected)
    }
    .buttonStyle(.plain)
    .help(name)
    .accessibilityLabel(name)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

#if DEBUG
  #Preview("Controlling, on the dark card") {
    HeaderControls(state: PreviewStates.controlling, pulse: 0) { _ in }
      .padding()
      .background(Palette.cardOnStage)
      .environment(\.colorScheme, .dark)
  }

  #Preview("Narrow") {
    HeaderControls(state: PreviewStates.controlling, pulse: 0) { _ in }
      .frame(width: 300)
      .padding()
  }
#endif
