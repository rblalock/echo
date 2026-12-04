import SwiftUI

/// The banner on the shared Mac while another Mac is connected, with Stop; and, when this Mac can't give what was
/// asked, a row saying so with the step that fixes it.
public struct BannerView: View {
  let state: BannerState
  let send: (BannerEvent) -> Void

  /// Creates the banner.
  public init(state: BannerState, send: @escaping (BannerEvent) -> Void) {
    self.state = state
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    VStack(alignment: .leading, spacing: ApprovalLayout.iconGap) {
      HStack(spacing: ApprovalLayout.iconGap) {
        AppIconArt(side: ApprovalLayout.bannerIcon)
        VStack(alignment: .leading, spacing: Typography.lineGap) {
          Text(state.title)
            .font(Typography.headline)
            .contentTransition(.opacity)
          Text(state.detail)
            .font(Typography.small)
            .foregroundStyle(.secondary)
            .contentTransition(.opacity)
        }
        Spacer(minLength: 0)
        Button(state.stop) { send(.stop) }
          .buttonStyle(.capsule)
      }
      if let fix = state.fix {
        fixRow(fix)
          .transition(.opacity)
      }
    }
    .padding(Spacing.m)
    .frame(width: ApprovalLayout.bannerWidth)
    .glassCard(radius: Radius.banner)
    // What the session may do changing, and a fix row coming, going or moving to its next step, come in one soft step
    // as the banner's height follows.
    .animation(Motion.strong(Motion.crossFade), value: state)
    .topOfWindow()
  }

  private func fixRow(_ fix: BannerState.Fix) -> some View {
    HStack(spacing: Spacing.s) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: ControlLayout.warningSymbol))
        .symbolRenderingMode(.multicolor)
        .accessibilityHidden(true)
      Text(fix.line)
        .font(Typography.help)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
      Spacer(minLength: 0)
      if let action = fix.action {
        Button(action.title) { send(.fix(action.event)) }
          .buttonStyle(.capsule(fix.isPrimary ? .primary : .plain, .small))
      }
    }
    .padding(ApprovalLayout.fixPadding)
    .background(Palette.fillSoft, in: RoundedRectangle(cornerRadius: Radius.group))
    .overlay {
      RoundedRectangle(cornerRadius: Radius.group)
        .strokeBorder(Palette.controlStroke, lineWidth: ControlLayout.hairline)
    }
    .accessibilityElement(children: .contain)
  }
}

#if DEBUG
  #Preview("A Mac connected, dark") {
    BannerView(state: PreviewStates.banner) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("A Mac connected") {
    BannerView(state: PreviewStates.banner) { _ in }
      .padding()
  }

  #Preview("No picture, and watching only") {
    VStack(spacing: Spacing.l) {
      BannerView(state: PreviewStates.bannerNoPicture) { _ in }
      BannerView(state: PreviewStates.bannerWatchingOnly) { _ in }
    }
    .padding()
  }

  #Preview("No picture, and watching only, dark") {
    VStack(spacing: Spacing.l) {
      BannerView(state: PreviewStates.bannerNoPicture) { _ in }
      BannerView(state: PreviewStates.bannerWatchingOnly) { _ in }
    }
    .padding()
    .preferredColorScheme(.dark)
  }
#endif
