import SwiftUI

/// One of the other Macs: its kind, its name and state, and Open on the row the pointer is on.
struct PanelMacRow: View {
  let mac: PanelMac
  let isHighlighted: Bool
  let hover: (Bool) -> Void
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      HStack(spacing: PanelLayout.rowGap) {
        Tile(
          symbol: mac.symbol,
          iconSize: PanelLayout.icon,
          foreground: mac.isDimmed ? Palette.resting : .primary
        )
        VStack(alignment: .leading, spacing: Typography.lineGap) {
          Text(mac.name)
            .font(Typography.name)
            .foregroundStyle(mac.isDimmed ? .secondary : .primary)
          HStack(spacing: ControlLayout.dotGap) {
            if mac.isSharing {
              StateDot(color: Palette.live)
                .transition(.scale.combined(with: .opacity))
            }
            Text(mac.detail)
              .font(Typography.caption)
              .foregroundStyle(.secondary)
              .contentTransition(.opacity)
          }
        }
        Spacer(minLength: 0)
        switch mac.reach {
        case .opening:
          ProgressView()
            .controlSize(.small)
            .transition(.opacity)
        case .open where isHighlighted:
          Text(mac.open)
            .font(Typography.callout)
            .foregroundStyle(Color.accentColor)
            .transition(.opacity)
        case .open, .closed:
          EmptyView()
        }
      }
      .padding(.horizontal, PanelLayout.rowPadding)
      .frame(height: PanelLayout.row)
    }
    .buttonStyle(RowButtonStyle(isLit: isHighlighted || mac.isOpening))
    .disabled(!mac.canOpen)
    .onHover(perform: hover)
  }
}

#if DEBUG
  #Preview("Lit, and offline") {
    VStack(spacing: 0) {
      PanelMacRow(mac: PreviewStates.macs[0], isHighlighted: true, hover: { _ in }) {}
      PanelMacRow(mac: PreviewStates.macs[3], isHighlighted: false, hover: { _ in }) {}
    }
    .frame(width: PanelLayout.width)
    .padding()
  }
#endif
