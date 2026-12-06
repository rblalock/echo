import SwiftUI

/// This Mac at the top of Settings' sidebar, on a card of its own: its icon, its name, and a green dot while it is
/// shared, or "Not shared".
struct ThisMacSummaryCard: View {
  let summary: ThisMacSummary

  var body: some View {
    HStack(spacing: MainLayout.iconGap) {
      Tile(symbol: summary.symbol, side: SettingsLayout.thisMacTile, iconSize: ControlLayout.formTileIcon)
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(summary.name)
          .font(Typography.headline)
        HStack(spacing: ControlLayout.dotGap) {
          StateDot(color: summary.isSharing ? Palette.live : Palette.resting)
          Text(summary.status)
            .font(Typography.caption)
            .foregroundStyle(.secondary)
        }
      }
      .lineLimit(1)
      Spacer(minLength: 0)
    }
    .padding(SettingsLayout.thisMacInset)
    .cardFace(radius: Radius.group)
    .accessibilityElement(children: .combine)
  }
}

#if DEBUG
  #Preview("Shared and not, dark") {
    VStack(spacing: Spacing.m) {
      ThisMacSummaryCard(summary: PreviewStates.settingsSidebar.thisMac)
      ThisMacSummaryCard(summary: PreviewStates.settingsSidebarNotShared.thisMac)
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
