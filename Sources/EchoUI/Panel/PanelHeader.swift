import SwiftUI

/// The panel's first row: Share this Mac, what that means now, and its switch.
struct PanelHeader: View {
  let title: String
  let detail: String
  let isOn: Bool
  let share: (Bool) -> Void

  var body: some View {
    HStack(spacing: Spacing.m) {
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(title)
          .font(Typography.headline)
        Text(detail)
          .font(Typography.caption)
          .foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
      Toggle(title, isOn: Binding(get: { isOn }, set: { share($0) }))
        .toggleStyle(.switch)
        .controlSize(.small)
        .labelsHidden()
    }
    .padding(.vertical, PanelLayout.headerPadding)
    .padding(.horizontal, PanelLayout.rowPadding)
  }
}

#if DEBUG
  #Preview("On") {
    let panel = PreviewStates.panelInUse
    PanelHeader(title: panel.shareTitle, detail: panel.shareDetail, isOn: panel.isSharing) { _ in }
      .frame(width: PanelLayout.width)
  }
#endif
