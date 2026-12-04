import SwiftUI

/// The empty Mac list once a look found none: two Macs, what to do on the other one, and Open Setup.
struct PanelEmpty: View {
  let title: String
  let detail: String
  let openSetup: String
  let open: () -> Void

  var body: some View {
    VStack(spacing: Spacing.xs) {
      Tile(symbol: "desktopcomputer.and.macbook", iconSize: PanelLayout.icon)
        .padding(.bottom, Spacing.xs)
      Text(title)
        .font(Typography.headline)
        .accessibilityAddTraits(.isHeader)
      Text(detail)
        .font(Typography.caption)
        .lineSpacing(Typography.captionLeading)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      Button(openSetup, action: open)
        .buttonStyle(.capsule)
        .padding(.top, Spacing.s)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(PanelLayout.emptyPadding)
  }
}

#if DEBUG
  #Preview("No other Macs yet") {
    let panel = PreviewStates.panelEmpty
    PanelEmpty(title: panel.emptyTitle, detail: panel.emptyDetail, openSetup: panel.openSetup) {}
      .frame(width: PanelLayout.width)
  }

  #Preview("No other Macs yet, dark") {
    let panel = PreviewStates.panelEmpty
    PanelEmpty(title: panel.emptyTitle, detail: panel.emptyDetail, openSetup: panel.openSetup) {}
      .frame(width: PanelLayout.width)
      .preferredColorScheme(.dark)
  }
#endif
