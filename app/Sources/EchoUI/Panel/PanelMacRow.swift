import SwiftUI

/// One of the other Macs: its kind, its name and state, and what a click does on the row the pointer is on. A row
/// that can't be opened says under the pointer what would open it.
struct PanelMacRow: View {
  let mac: PanelMac
  let isHighlighted: Bool
  /// Whether the pointer is on it, kept by the panel so each opening starts with none.
  let isPointed: Bool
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
            .lineLimit(1)
            .foregroundStyle(mac.isDimmed ? .secondary : .primary)
          HStack(spacing: ControlLayout.dotGap) {
            if let dot = mac.dot {
              StateDot(color: color(dot))
                .transition(.scale.combined(with: .opacity))
            }
            Text(mac.detail(hovering: isPointed))
              .font(Typography.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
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
    .accessibilityHint(mac.hint ?? "")
    .onHover(perform: hover)
  }

  private func color(_ dot: PanelMac.Dot) -> Color {
    switch dot {
    case .live: Palette.live
    case .caution: Palette.waiting
    case .open: Palette.acting
    }
  }
}

#if DEBUG
  #Preview("Lit, and offline under the pointer") {
    VStack(spacing: 0) {
      PanelMacRow(mac: PreviewStates.macs[0], isHighlighted: true, isPointed: false, hover: { _ in }) {}
      PanelMacRow(mac: PreviewStates.macs[3], isHighlighted: false, isPointed: true, hover: { _ in }) {}
    }
    .frame(width: PanelLayout.width)
    .padding()
  }

  #Preview("In a window, Switch, and the caution, dark") {
    VStack(spacing: 0) {
      ForEach(PreviewStates.panelVisiting.macs) { mac in
        PanelMacRow(mac: mac, isHighlighted: mac.id == "work", isPointed: false, hover: { _ in }) {}
      }
    }
    .frame(width: PanelLayout.width)
    .padding()
    .preferredColorScheme(.dark)
  }
#endif
