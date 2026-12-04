import SwiftUI

/// The viewer's toolbar: a band above the picture with the Mac's name and state, the display, Watch or Control, Fit
/// or 100%, the stats and full screen, and Disconnect. Without a picture, only the name, the state and the trailing
/// button stay, and once the visit has ended, only the name and the state. Narrow, the segments show their icons only,
/// then Fit · 100% and the display give way.
public struct ViewerToolbar: View {
  let state: ViewerChromeState
  /// The room at the start: the window's buttons, or a margin in full screen.
  let leading: Double
  /// Bumped when the person clicks the picture while watching: Control bounces once.
  let pulse: Int
  let send: (ViewerEvent) -> Void

  /// Creates the toolbar.
  public init(
    state: ViewerChromeState,
    leading: Double,
    pulse: Int,
    send: @escaping (ViewerEvent) -> Void
  ) {
    self.state = state
    self.leading = leading
    self.pulse = pulse
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    HStack(spacing: Spacing.s) {
      title
      Spacer(minLength: Spacing.s)
      if state.hasPicture {
        ViewThatFits(in: .horizontal) {
          controls(iconsOnly: false, full: true)
          controls(iconsOnly: true, full: true)
          controls(iconsOnly: true, full: false)
        }
        .transition(.opacity)
      }
      if let trailing = state.trailing {
        Button(trailing) { send(.leave) }
          .buttonStyle(.toolbarCapsule)
          .transition(.opacity)
      }
    }
    .padding(.leading, leading)
    .padding(.trailing, Spacing.m)
    .frame(height: ViewerLayout.toolbar)
    .background {
      Color.clear
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }
    .overlay(alignment: .bottom) {
      if !state.hasPicture {
        Divider()
      }
    }
    // The controls come and go with the picture as the message cross-fades with it. Watch and Control answer at once,
    // as a keyboard toggle must: only the segment's highlight moves.
    .animation(Motion.strong(Motion.crossFade), value: state.hasPicture)
    .animation(Motion.strong(Motion.crossFade), value: state.trailing)
  }

  private var title: some View {
    VStack(alignment: .leading, spacing: Typography.lineGap) {
      Text(state.name)
        .font(Typography.headline)
      HStack(spacing: ControlLayout.dotGap) {
        StateDot(color: color(state.dot))
        Text(state.status)
          .font(Typography.caption)
          .foregroundStyle(.secondary)
      }
    }
    .lineLimit(1)
    .truncationMode(.tail)
    .layoutPriority(1)
  }

  private func controls(iconsOnly: Bool, full: Bool) -> some View {
    GlassEffectContainer(spacing: Spacing.s) {
      HStack(spacing: Spacing.s) {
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
          send(mode == .watching ? .watch : .control)
        }
        .disabled(!state.canControl)
        if full {
          SegmentedCapsule(
            label: state.scaleLabel,
            items: [
              .init(value: ViewerScale.fit, title: state.fit), .init(value: ViewerScale.actual, title: state.actual),
            ],
            selected: state.scale
          ) { send(.scale($0)) }
        }
        HStack(spacing: 0) {
          iconButton("waveform.path.ecg", state.stats, selected: state.showsStats) { send(.toggleStats) }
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
        selection: Binding(get: { state.shownDisplay }, set: { send(.showDisplay($0)) })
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

  private func color(_ dot: ViewerDot) -> Color {
    switch dot {
    case .live: Palette.live
    case .acting: Palette.acting
    case .waiting: Palette.waiting
    case .resting: Palette.resting
    }
  }
}

#if DEBUG
  #Preview("Controlling") {
    ViewerToolbar(
      state: PreviewStates.controlling,
      leading: 76,
      pulse: 0
    ) { _ in }
    .frame(width: 900)
  }

  #Preview("Narrow, dark") {
    ViewerToolbar(
      state: PreviewStates.controlling,
      leading: 76,
      pulse: 0
    ) { _ in }
    .frame(width: 560)
    .preferredColorScheme(.dark)
  }

  #Preview("Ended, no button") {
    ViewerToolbar(
      state: PreviewStates.endedChrome,
      leading: 76,
      pulse: 0
    ) { _ in }
    .frame(width: 560)
  }
#endif
