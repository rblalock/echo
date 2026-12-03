import SwiftUI

/// What fills the window when there is no picture: an icon, what happened, what to do, and sometimes a code or a
/// button.
public struct ViewerMessageView: View {
  let message: ViewerMessage
  let send: (ViewerEvent) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the message.
  public init(message: ViewerMessage, send: @escaping (ViewerEvent) -> Void) {
    self.message = message
    self.send = send
  }

  // Breathing while busy; held still at 60% with Reduce Motion on.
  private var phases: [Double] {
    guard message.isBusy else {
      return [1]
    }
    return reduceMotion ? [Motion.breatheStill] : [1, Motion.breatheLow]
  }

  /// The view's content.
  public var body: some View {
    VStack(spacing: 0) {
      Group {
        if let symbol = message.symbol {
          Image(systemName: symbol)
            .font(.system(size: ViewerLayout.messageSymbol))
            .foregroundStyle(.secondary)
        } else {
          EchoMark(active: false)
            .foregroundStyle(.secondary)
            .frame(width: ViewerLayout.messageMark, height: ViewerLayout.messageMark)
            .phaseAnimator(phases) { view, opacity in
              view.opacity(opacity)
            } animation: { _ in
              .easeInOut(duration: Motion.breath)
            }
        }
      }
      .frame(width: ViewerLayout.messageIcon, height: ViewerLayout.messageIcon)
      .background(Palette.fill, in: Circle())
      .padding(.bottom, Spacing.m)
      Text(message.title)
        .font(Typography.stateTitle)
        .contentTransition(.opacity)
      Text(message.body)
        .lineSpacing(Typography.smallLeading)
        .contentTransition(.opacity)
        .font(Typography.small)
        .foregroundStyle(.secondary)
        .padding(.top, Spacing.xs)
      if let code = message.code {
        Text(code)
          .font(Typography.viewerCode)
          .tracking(Typography.viewerCodeSize * Typography.codeSpacing)
          .padding(.leading, Typography.viewerCodeSize * Typography.codeSpacing)
          .textSelection(.enabled)
          .padding(.top, Spacing.m)
      }
      if let action = message.action {
        // The whole capsule takes the click and darkens while pressed.
        Button(action.title) { send(action.event) }
          .buttonStyle(.capsule(action.isDefault ? .primary : .plain, .large))
          .keyboardShortcut(action.isDefault ? .defaultAction : nil)
          .padding(.top, ViewerLayout.capsulePadding)
      }
    }
    .multilineTextAlignment(.center)
    .animation(Motion.strong(Motion.crossFade), value: message)
    .frame(maxWidth: ViewerLayout.messageWidth)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.stage)
  }
}

#if DEBUG
  #Preview("Waiting for approval, dark") {
    ViewerMessageView(message: PreviewStates.waiting) { _ in }
      .frame(width: 520, height: 325)
      .preferredColorScheme(.dark)
  }

  #Preview("Waiting for approval") {
    ViewerMessageView(message: PreviewStates.waiting) { _ in }
      .frame(width: 520, height: 325)
  }
#endif
