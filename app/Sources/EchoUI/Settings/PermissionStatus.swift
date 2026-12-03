import SwiftUI

/// Where a permission stands, at the end of its row: On, or the button that moves it on.
struct PermissionStatus: View {
  let row: PermissionRowState
  let send: (SettingsEvent) -> Void

  var body: some View {
    Group {
      switch row.status {
      case .on(let on):
        OnStatus(text: on)
          .transition(.opacity.combined(with: .scale))
      case .allow(let allow):
        Button(allow) { send(.allow(row.id)) }
          .buttonStyle(.capsule)
          .transition(.opacity)
      case .openSettings(let open):
        Button(open) { send(.openSettings(row.id)) }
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
      case .reopen(let reopen, let open):
        HStack(spacing: Spacing.s) {
          Button(open) { send(.openSettings(row.id)) }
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
      PermissionStatus(row: PreviewStates.permission(.reopen("Reopen", settings: "Open Settings"))) { _ in }
      PermissionStatus(row: PreviewStates.permission(.reopening("Reopening…"))) { _ in }
    }
    .padding()
  }
#endif
