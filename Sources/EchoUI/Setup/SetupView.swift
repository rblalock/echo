import SwiftUI

/// Setup: one page, no steps to click through. Each row updates by itself, and the line at the bottom says what is
/// left. On a screen too short for it all, the rows scroll and the line with Done stays whole at the bottom.
public struct SetupView: View {
  let state: SetupState
  /// The most it is drawn: the room the screen gives the window.
  let most: CGFloat
  let send: (SettingsEvent) -> Void
  let choose: (SetupChoice) -> Void

  /// Creates Setup.
  ///
  /// - Parameters:
  ///   - state: What it draws.
  ///   - most: The most it is drawn: the room the screen gives the window.
  ///   - send: Receives what the person changes in its rows, as Settings' do.
  ///   - choose: Receives Later or Done.
  public init(
    state: SetupState,
    most: CGFloat,
    send: @escaping (SettingsEvent) -> Void,
    choose: @escaping (SetupChoice) -> Void
  ) {
    self.state = state
    self.most = most
    self.send = send
    self.choose = choose
  }

  /// The view's content.
  public var body: some View {
    FooterLayout(most: most) {
      ScrollView {
        rows
      }
      .scrollBounceBehavior(.basedOnSize)
      // Rows scrolled up fade out under the title bar rather than run into the window buttons. At rest nothing is
      // there: the hero starts below it. The system's own edge effect needs the title bar's safe area, which Setup
      // leaves out.
      .mask {
        VStack(spacing: .zero) {
          LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
            .frame(height: WindowChrome.plainTitleBar)
          Color.black
        }
      }
      footer
    }
    .frame(width: SettingsLayout.setupWidth)
    .background(Palette.window)
    .topOfWindow()
  }

  private var rows: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        AppIconArt(side: SettingsLayout.heroIcon)
          .padding(.bottom, Spacing.m)
        Text(state.title)
          .font(Typography.hero)
        Text(state.subtitle)
          .font(Typography.body)
          .lineSpacing(Typography.bodyLeading)
          .foregroundStyle(.secondary)
          .padding(.top, Spacing.xs)
      }
      .padding(
        EdgeInsets(top: SettingsLayout.heroTop, leading: Spacing.xxxl, bottom: Spacing.xxl, trailing: Spacing.xxxl)
      )
      VStack(alignment: .leading, spacing: Spacing.xl) {
        FormGroup(title: state.thisMacTitle, separator: SettingsLayout.setupSeparator) {
          FormRow(symbol: state.shareSymbol, title: state.share.title, detail: state.share.detail) {
            Toggle(state.share.title, isOn: Binding(get: { state.share.isOn }, set: { send(.share($0)) }))
              .toggleStyle(.switch)
              .controlSize(.small)
              .labelsHidden()
          }
          if let problem = state.shareProblem {
            WarningRow(row: problem, send: send, tiled: true)
              .transition(.opacity)
          }
          ForEach(state.permissions) { permission in
            PermissionRow(row: permission, send: send)
              .transition(.opacity)
          }
        }
        // Rows come and go with sharing in one soft step, as the window grows to them.
        .animation(Motion.strong(Motion.crossFade), value: state.permissions)
        .animation(Motion.strong(Motion.crossFade), value: state.shareProblem)
        FormGroup(title: state.findingTitle, footnote: state.findingFootnote, separator: SettingsLayout.setupSeparator)
        {
          finder(state.tailscale)
          finder(state.network)
        }
        FormGroup(title: state.newMacsTitle) {
          FormRow(symbol: state.approveSymbol, title: state.approveTitle, detail: state.approveDetail) {
            EmptyView()
          }
        }
      }
      .padding(EdgeInsets(top: 0, leading: Spacing.xxl, bottom: Spacing.xxl, trailing: Spacing.xxl))
    }
  }

  // The line saying what is left, with Later and Done, always whole at the bottom.
  private var footer: some View {
    VStack(spacing: 0) {
      Divider()
      HStack(spacing: Spacing.s) {
        StateDot(color: state.isReady ? Palette.live : Palette.waiting, side: ControlLayout.statusDot)
        Text(state.status)
          .font(Typography.small)
          .foregroundStyle(.secondary)
          .contentTransition(.opacity)
        Spacer()
        if let later = state.later {
          Button(later) { choose(.later) }
            .buttonStyle(.capsule(.plain, .large))
        }
        Button(state.done) { choose(.done) }
          .buttonStyle(.capsule(.primary, .large))
          .disabled(!state.isReady)
          .keyboardShortcut(.defaultAction)
      }
      .padding(.horizontal, Spacing.xxl)
      .padding(.vertical, Spacing.l)
      // Ready turns the dot green, says so and lets Done be clicked in one soft step.
      .animation(Motion.strong(Motion.crossFade), value: state.isReady)
      .animation(Motion.strong(Motion.crossFade), value: state.status)
    }
  }

  // A way of finding Macs ends in On once it works, or in the step that makes it work.
  private func finder(_ row: FinderRowState) -> some View {
    FormRow(symbol: row.symbol, title: row.title, detail: row.detail) {
      if let on = row.on {
        OnStatus(text: on)
      }
      if let action = row.action {
        Button(action.title) { send(action.event) }
          .buttonStyle(.capsule)
      }
    }
  }
}

#if DEBUG
  #Preview("Ready, dark") {
    SetupView(state: PreviewStates.setupReady, most: .infinity, send: { _ in }, choose: { _ in })
      .preferredColorScheme(.dark)
  }

  #Preview("One thing left, on a short screen") {
    SetupView(state: PreviewStates.setup, most: 500, send: { _ in }, choose: { _ in })
  }

  #Preview("Nothing found, without Tailscale") {
    SetupView(state: PreviewStates.setupNoTailscale, most: .infinity, send: { _ in }, choose: { _ in })
  }

  #Preview("Nothing found, with Tailscale, dark") {
    SetupView(state: PreviewStates.setupNoneOnline, most: .infinity, send: { _ in }, choose: { _ in })
      .preferredColorScheme(.dark)
  }

  #Preview("Sharing couldn't start, permissions turned down") {
    SetupView(state: PreviewStates.setupCantListen, most: .infinity, send: { _ in }, choose: { _ in })
  }

  #Preview("Sharing couldn't start, permissions turned down, dark") {
    SetupView(state: PreviewStates.setupCantListen, most: .infinity, send: { _ in }, choose: { _ in })
      .preferredColorScheme(.dark)
  }
#endif
