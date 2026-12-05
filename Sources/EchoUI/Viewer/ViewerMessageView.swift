import SwiftUI

/// What fills the card's stage when there is no picture: the Mac it is about with what happened on its corner, the
/// title and one line under it, then a code, a quiet wait or the buttons that lead on, and sometimes a help line. While
/// connecting, Echo's mark swaps its parts instead of a Mac.
struct ViewerMessageView: View {
  let message: ViewerMessage
  /// What it stands on, which the badge's ring is drawn in too.
  let ground: Color
  let send: (ViewerEvent) -> Void
  @FocusState private var focused: Bool

  /// Creates the message on `ground`, the card's.
  init(message: ViewerMessage, ground: Color, send: @escaping (ViewerEvent) -> Void) {
    self.message = message
    self.ground = ground
    self.send = send
  }

  var body: some View {
    VStack(spacing: 0) {
      figure
      Text(message.title)
        .font(Typography.stateTitle)
        .contentTransition(.opacity)
      Text(message.body)
        .font(Typography.body)
        .lineSpacing(Typography.bodyLeading)
        .foregroundStyle(.secondary)
        .contentTransition(.opacity)
        .padding(.top, ViewerLayout.bodyGap)
      if let code = message.code {
        codeBox(code)
      }
      if let waiting = message.waiting {
        HStack(spacing: Spacing.s) {
          ProgressView()
            .controlSize(.small)
          Text(waiting)
        }
        .font(Typography.small)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .padding(.top, ViewerLayout.waitingGap)
      } else if message.secondary != nil || message.action != nil {
        HStack(spacing: ViewerLayout.actionGap) {
          if let secondary = message.secondary {
            button(secondary)
          }
          if let action = message.action {
            button(action)
          }
        }
        .padding(.top, ViewerLayout.actionsGap)
      }
      if let help = message.help {
        helpLine(help, path: message.helpPath)
          .frame(maxWidth: ViewerLayout.helpWidth)
          .padding(.top, ViewerLayout.helpGap)
      }
    }
    .multilineTextAlignment(.center)
    .animation(Motion.strong(Motion.crossFade), value: message)
    .frame(maxWidth: ViewerLayout.messageWidth)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(ground)
    // Esc closes an ended visit from anywhere on the stage; no button takes it, as Close is sometimes the default.
    .focusable(message.escape != nil)
    .focused($focused)
    .focusEffectDisabled()
    .onKeyPress(.escape) {
      guard let escape = message.escape else {
        return .ignored
      }
      send(escape)
      return .handled
    }
    .onChange(of: message.escape, initial: true) {
      focused = message.escape != nil
    }
  }

  @ViewBuilder private var figure: some View {
    if let device = message.device {
      DeviceBadge(device: device, badge: message.badge, figure: .message, ground: ground)
        .padding(.bottom, ViewerLayout.deviceGap)
    }
  }

  private func codeBox(_ code: String) -> some View {
    VStack(spacing: Spacing.xxs) {
      if let label = message.codeLabel {
        Text(label)
          .font(Typography.caption)
          .foregroundStyle(.secondary)
      }
      Text(code)
        .font(Typography.viewerCode)
        .tracking(Typography.viewerCodeSize * Typography.codeSpacing)
        .padding(.leading, Typography.viewerCodeSize * Typography.codeSpacing)
        .textSelection(.enabled)
    }
    .padding(ViewerLayout.codeBoxPadding)
    .background(Palette.fillSoft, in: RoundedRectangle(cornerRadius: Radius.group))
    .accessibilityElement(children: .combine)
    .padding(.top, ViewerLayout.codeGap)
  }

  private func button(_ action: ViewerAction) -> some View {
    // The whole capsule takes the click and darkens while pressed.
    Button(action.title) { send(action.event) }
      .buttonStyle(.capsule(action.isDefault ? .primary : .plain, .large))
      .keyboardShortcut(action.isDefault ? .defaultAction : nil)
  }

  private func helpLine(_ lead: String, path: String?) -> Text {
    // Secondary, not tertiary: tertiary is under 2.3:1 on the stage in either appearance.
    let lead = Text(lead)
      .font(Typography.help)
      .foregroundStyle(.secondary)
    guard let path else {
      return lead
    }
    let strong = Text(path)
      .font(Typography.helpStrong)
      .foregroundStyle(.secondary)
    return Text("\(lead) \(strong)")
  }
}

#if DEBUG
  #Preview("Ended") {
    ViewerMessageView(message: PreviewStates.ended, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Ended, dark") {
    ViewerMessageView(message: PreviewStates.ended, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
      .preferredColorScheme(.dark)
  }

  #Preview("Not the paired Mac") {
    ViewerMessageView(message: PreviewStates.otherKey, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Pairing lost") {
    ViewerMessageView(message: PreviewStates.lostPairing, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Compare the code") {
    ViewerMessageView(message: PreviewStates.compare, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Waiting for Allow") {
    ViewerMessageView(message: PreviewStates.matched, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Screen Recording off there") {
    ViewerMessageView(message: PreviewStates.screenRecordingOff, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Echo reopening there") {
    ViewerMessageView(message: PreviewStates.reopening, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
  }

  #Preview("Codes didn't match, dark") {
    ViewerMessageView(message: PreviewStates.codesDiffer, ground: Palette.card) { _ in }
      .frame(width: 520, height: 325)
      .preferredColorScheme(.dark)
  }

  #Preview("Every state") {
    ScrollView {
      VStack(spacing: 0) {
        ForEach(PreviewStates.everyState, id: \.title) { message in
          ViewerMessageView(message: message, ground: Palette.card) { _ in }
            .frame(width: 520, height: 325)
          Divider()
        }
      }
    }
    .frame(height: 650)
  }

  #Preview("Every state, dark") {
    ScrollView {
      VStack(spacing: 0) {
        ForEach(PreviewStates.everyState, id: \.title) { message in
          ViewerMessageView(message: message, ground: Palette.card) { _ in }
            .frame(width: 520, height: 325)
          Divider()
        }
      }
    }
    .frame(height: 650)
    .preferredColorScheme(.dark)
  }
#endif
