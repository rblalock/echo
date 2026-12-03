import SwiftUI

/// A permission: what it is for, then On, Allow…, or Open Settings.
struct PermissionRow: View {
  let row: PermissionRowState
  let send: (SettingsEvent) -> Void

  var body: some View {
    FormRow(
      symbol: row.symbol,
      title: row.title,
      detail: row.detail
    ) {
      PermissionStatus(row: row, send: send)
    }
  }
}

#if DEBUG
  #Preview("Each state") {
    FormGroup(separator: SettingsLayout.setupSeparator) {
      PermissionRow(row: PreviewStates.screenRecording) { _ in }
      PermissionRow(row: PreviewStates.accessibility) { _ in }
      PermissionRow(row: PreviewStates.permission(.openSettings("Open Settings"))) { _ in }
      PermissionRow(row: PreviewStates.permission(.reopen("Reopen", settings: "Open Settings"))) { _ in }
      PermissionRow(row: PreviewStates.permission(.reopening("Reopening…"))) { _ in }
    }
    .padding()
    .frame(width: SettingsLayout.setupWidth)
  }
#endif
