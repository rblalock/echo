import SwiftUI

/// Where a permission stands, at the end of its row: On, or the buttons that move it on.
struct PermissionStatus: View {
  let row: PermissionRowState
  let send: (SettingsEvent) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Group {
      switch row.status {
      case .on(let on):
        OnStatus(text: on)
          .transition(MarkEntrance.landing(still: reduceMotion))
      case .allow(let allow):
        Button(allow) { send(.allow(row.id)) }
          .buttonStyle(.capsule)
          .transition(.opacity)
      case .reopening(let reopening):
        HStack(spacing: Spacing.s) {
          ProgressView()
            .controlSize(.small)
          Text(reopening)
            .font(Typography.small)
            .foregroundStyle(.secondary)
        }
        .transition(.opacity)
      case .reopen(let reopen, let allow):
        HStack(spacing: Spacing.s) {
          Button(allow) { send(.allow(row.id)) }
            .buttonStyle(.capsule)
          Button(reopen) { send(.reopen) }
            .buttonStyle(.capsule(.primary, .small))
        }
        .transition(.opacity)
      }
    }
    // The status changes as macOS reports it, in one soft step.
    .animation(Motion.strong(Motion.crossFade), value: row.status)
  }
}

#if DEBUG
  #Preview("Each status") {
    VStack(alignment: .trailing, spacing: Spacing.m) {
      PermissionStatus(row: PreviewStates.screenRecording) { _ in }
      PermissionStatus(row: PreviewStates.accessibility) { _ in }
      PermissionStatus(row: PreviewStates.permission(.reopen("Reopen", allow: "Allow…"))) { _ in }
      PermissionStatus(row: PreviewStates.permission(.reopening("Reopening…"))) { _ in }
    }
    .padding()
  }
#endif
