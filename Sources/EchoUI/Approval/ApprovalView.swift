import SwiftUI

/// The prompt on the shared Mac: who is asking, the code to compare, what it may do, and the answer. Return allows,
/// Esc doesn't. Once nobody answered in time, only what happened, taking no clicks.
public struct ApprovalView: View {
  let state: ApprovalState
  let send: (ApprovalEvent) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the prompt.
  public init(state: ApprovalState, send: @escaping (ApprovalEvent) -> Void) {
    self.state = state
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    VStack(spacing: 0) {
      AppIconArt(side: ApprovalLayout.icon)
        .padding(.bottom, ApprovalLayout.iconGap)
      Text(state.title)
        .font(Typography.headline)
      Text(state.message)
        .font(Typography.caption)
        .lineSpacing(Typography.captionLeading)
        .foregroundStyle(.secondary)
        .padding(.top, ApprovalLayout.messageGap)
        .padding(.horizontal, Spacing.s)
      if !state.ranOut {
        asking
      }
    }
    .multilineTextAlignment(.center)
    .padding(EdgeInsets(top: Spacing.xl, leading: Spacing.l, bottom: Spacing.l, trailing: Spacing.l))
    .frame(width: ApprovalLayout.width)
    .glassCard(radius: Radius.prompt)
    .allowsHitTesting(!state.ranOut)
    .topOfWindow()
  }

  @ViewBuilder private var asking: some View {
    VStack(spacing: Spacing.xs) {
      Text(state.codeLabel)
        .font(Typography.caption)
        .foregroundStyle(.secondary)
      Text(state.code)
        .font(Typography.promptCode)
        .tracking(Typography.promptCodeSize * Typography.codeSpacing)
        .padding(.leading, Typography.promptCodeSize * Typography.codeSpacing)
        .textSelection(.enabled)
    }
    .padding(.top, ApprovalLayout.iconGap)
    .padding(.bottom, Spacing.m)
    .frame(maxWidth: .infinity)
    .background(Palette.fillSoft, in: RoundedRectangle(cornerRadius: Radius.group))
    .padding(.top, ApprovalLayout.codeGap)
    .padding(.bottom, Spacing.m)
    VStack(alignment: .leading, spacing: Spacing.s) {
      Toggle(state.control, isOn: Binding(get: { state.controls }, set: { send(.letControl($0)) }))
      Toggle(state.remember, isOn: Binding(get: { state.remembers }, set: { send(.remember($0)) }))
    }
    .toggleStyle(.checkbox)
    .font(Typography.small)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Spacing.xs)
    HStack(spacing: Spacing.s) {
      Button(state.deny) { send(.deny) }
        .buttonStyle(.capsule(.plain, .large, fills: true))
        .keyboardShortcut(.cancelAction)
      Button(state.allow) { send(.allow) }
        .buttonStyle(.capsule(.primary, .large, fills: true))
        .keyboardShortcut(.defaultAction)
    }
    .padding(.top, ApprovalLayout.codeGap)
    Text(state.countdown)
      .font(Typography.caption)
      .foregroundStyle(state.urgent ? AnyShapeStyle(Palette.waiting) : AnyShapeStyle(.tertiary))
      .monospacedDigit()
      .contentTransition(countdownChange)
      // Each second rolls down, and the last ten turn orange as they begin.
      .animation(Motion.numberChange, value: state.countdown)
      .padding(.top, ApprovalLayout.iconGap)
  }

  // The countdown's digits roll down; with Reduce Motion they cross-fade.
  private var countdownChange: ContentTransition {
    reduceMotion ? .opacity : .numericText(countsDown: true)
  }
}

#if DEBUG
  #Preview("A Mac asking, dark") {
    ApprovalView(state: PreviewStates.approval) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("A Mac asking") {
    ApprovalView(state: PreviewStates.approval) { _ in }
      .padding()
  }

  #Preview("Last ten seconds, dark") {
    ApprovalView(state: PreviewStates.approvalUrgent) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Last ten seconds") {
    ApprovalView(state: PreviewStates.approvalUrgent) { _ in }
      .padding()
  }

  #Preview("Ran out, dark") {
    ApprovalView(state: PreviewStates.approvalRanOut) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Ran out") {
    ApprovalView(state: PreviewStates.approvalRanOut) { _ in }
      .padding()
  }
#endif
