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
        MacRowLabel(
          symbol: mac.symbol,
          name: mac.name,
          detail: mac.detail(hovering: isPointed),
          dot: mac.dot?.color,
          isDimmed: mac.isDimmed
        )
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

  #Preview("Open here, Switch, and the caution, dark") {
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
