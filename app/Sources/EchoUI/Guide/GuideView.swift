import SwiftUI

/// The permission guide: a card beside System Settings with which permission and what to do, Echo's icon to drag
/// into the list, a checklist with the step to do now lit, the rarer fix, and where it stands. Nothing on it is
/// primary: the next step is in System Settings. The app hands in the icon, which it makes draggable.
public struct GuideView<DragIcon: View>: View {
  let state: GuideState
  let icon: DragIcon
  let send: (GuideEvent) -> Void

  /// Creates the guide.
  ///
  /// - Parameters:
  ///   - state: What it draws.
  ///   - icon: Echo's icon, to drag.
  ///   - send: Receives what the person does.
  public init(state: GuideState, icon: DragIcon, send: @escaping (GuideEvent) -> Void) {
    self.state = state
    self.icon = icon
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text(state.label)
          .font(Typography.section)
          .foregroundStyle(.secondary)
        if let title = state.title {
          Text(title)
            .font(Typography.stateTitle)
            .accessibilityAddTraits(.isHeader)
        }
        if let line = state.line {
          Text(line)
            .font(Typography.small)
            .foregroundStyle(.secondary)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      if let caption = state.wellCaption {
        DragWell(icon: icon, caption: caption)
      }
      if let move = state.moveFirst {
        VStack(alignment: .leading, spacing: Spacing.s) {
          Text(move.text)
            .font(Typography.body)
            .fixedSize(horizontal: false, vertical: true)
          Button(move.action) { send(.showInFinder) }
            .buttonStyle(.capsule)
        }
      } else {
        VStack(spacing: Spacing.xxs) {
          ForEach(state.steps) { GuideStepRow(step: $0) }
        }
      }
      if let hint = state.hint {
        Text(hint)
          .font(Typography.caption)
          .foregroundStyle(.tertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(spacing: Spacing.s) {
        status
        Spacer(minLength: Spacing.s)
        if let reopen = state.reopen {
          Button(reopen) { send(.reopen) }
            .buttonStyle(.capsule)
        }
        Button(state.close) { send(.close) }
          .buttonStyle(.capsule)
      }
    }
    .padding(Spacing.l)
    .frame(width: GuideLayout.width)
    .glassCard(radius: Radius.panel)
    // A step ticking, a permission moving on and the status changing come in one soft step; under Reduce Motion it
    // is the same fade, which moves nothing.
    .animation(Motion.strong(Motion.crossFade), value: state)
    .topOfWindow()
  }

  @ViewBuilder private var status: some View {
    switch state.status {
    case .waiting(let text):
      HStack(spacing: Spacing.xs) {
        StateDot(color: Palette.waiting)
        Text(text)
          .font(Typography.small)
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)
    case .on(let text):
      OnStatus(text: text)
    case .reopening(let text):
      HStack(spacing: Spacing.s) {
        ProgressView()
          .controlSize(.small)
        Text(text)
          .font(Typography.small)
          .foregroundStyle(.secondary)
      }
    }
  }
}

#if DEBUG
  extension GuideView where DragIcon == AppIconArt {
    /// The guide as previews show it: Echo's art for the icon, on a neutral sample behind the glass.
    static func sample(_ state: GuideState) -> some View {
      GuideView(state: state, icon: AppIconArt(side: GuideLayout.icon)) { _ in }
        .padding(Spacing.xxl)
        .background(
          LinearGradient(colors: [Palette.stage, Palette.fill], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }

    /// Every state side by side.
    static var every: some View {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: GuideLayout.width + Spacing.xxl * 2))]) {
          ForEach(PreviewStates.everyGuide, id: \.name) { sample($0.state) }
        }
      }
      .frame(width: 1100, height: 1600)
    }
  }

  #Preview("Every state") {
    GuideView.every
  }

  #Preview("Every state, dark") {
    GuideView.every
      .preferredColorScheme(.dark)
  }

  #Preview("Accessibility, start") {
    GuideView.sample(PreviewStates.guideAccessibility)
  }

  #Preview("Screen Recording, dropped, dark") {
    GuideView.sample(PreviewStates.guideScreenRecording)
      .preferredColorScheme(.dark)
  }
#endif
