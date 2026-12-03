import SwiftUI

/// The prompt on the shared Mac: who is asking, the code to compare, what it may do, and the answer. Return allows,
/// Esc doesn't.
public struct ApprovalView: View {
  let state: ApprovalState
  let send: (ApprovalEvent) -> Void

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
        .foregroundStyle(.tertiary)
        .monospacedDigit()
        .padding(.top, ApprovalLayout.iconGap)
    }
    .multilineTextAlignment(.center)
    .padding(EdgeInsets(top: Spacing.xl, leading: Spacing.l, bottom: Spacing.l, trailing: Spacing.l))
    .frame(width: ApprovalLayout.width)
    .glassCard(radius: Radius.prompt)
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
#endif
