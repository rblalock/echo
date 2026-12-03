import SwiftUI

/// Setup: one page, no steps to click through. Each row updates by itself, and the line at the bottom says what is
/// left.
public struct SetupView: View {
  let state: SetupState
  let send: (SettingsEvent) -> Void
  let choose: (SetupChoice) -> Void

  /// Creates Setup.
  ///
  /// - Parameters:
  ///   - state: What it draws.
  ///   - send: Receives what the person changes in its rows, as Settings' do.
  ///   - choose: Receives Later or Done.
  public init(
    state: SetupState,
    send: @escaping (SettingsEvent) -> Void,
    choose: @escaping (SetupChoice) -> Void
  ) {
    self.state = state
    self.send = send
    self.choose = choose
  }

  /// The view's content.
  public var body: some View {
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
          ForEach(state.permissions) { permission in
            PermissionRow(row: permission, send: send)
              .transition(.opacity)
          }
        }
        // Rows come and go with sharing in one soft step, as the window grows to them.
        .animation(Motion.strong(Motion.crossFade), value: state.permissions)
        FormGroup(title: state.findingTitle, footnote: state.findingFootnote, separator: SettingsLayout.setupSeparator)
        {
          FormRow(
            symbol: state.tailscale.symbol,
            title: state.tailscale.title,
            detail: state.tailscale.detail
          ) {
            if let on = state.tailscale.on {
              OnStatus(text: on)
            }
          }
          FormRow(symbol: state.network.symbol, title: state.network.title, detail: state.network.detail) {
            if let on = state.network.on {
              OnStatus(text: on)
            }
          }
        }
        FormGroup(title: state.newMacsTitle) {
          FormRow(symbol: state.approveSymbol, title: state.approveTitle, detail: state.approveDetail) {
            EmptyView()
          }
        }
      }
      .padding(EdgeInsets(top: 0, leading: Spacing.xxl, bottom: Spacing.xxl, trailing: Spacing.xxl))
      Divider()
      HStack(spacing: Spacing.s) {
        StateDot(color: state.isReady ? Palette.live : Palette.waiting, side: ControlLayout.statusDot)
        Text(state.status)
          .font(Typography.small)
          .foregroundStyle(.secondary)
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
    }
    .frame(width: SettingsLayout.setupWidth)
    .background(Palette.window)
  }
}

#if DEBUG
  #Preview("Ready, dark") {
    SetupView(state: PreviewStates.setupReady, send: { _ in }, choose: { _ in })
      .preferredColorScheme(.dark)
  }

  #Preview("One thing left") {
    SetupView(state: PreviewStates.setup, send: { _ in }, choose: { _ in })
  }
#endif
