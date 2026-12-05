import SwiftUI

/// A Mac as the panel and the sidebar both list it: its kind in a round tile, its name, and its state with its dot; an
/// offline one faded.
struct MacRowLabel: View {
  /// The SF Symbol for its kind.
  let symbol: String
  let name: String
  /// What its state line says.
  let detail: String
  /// The dot before the state, if any.
  let dot: Color?
  /// Whether it is drawn faded, as an offline Mac is.
  let isDimmed: Bool

  var body: some View {
    HStack(spacing: ControlLayout.macRowGap) {
      Tile(symbol: symbol, iconSize: ControlLayout.macRowIcon, foreground: isDimmed ? Palette.resting : .primary)
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(name)
          .font(Typography.name)
          .foregroundStyle(isDimmed ? .secondary : .primary)
        HStack(spacing: ControlLayout.dotGap) {
          if let dot {
            StateDot(color: dot)
              .transition(.scale.combined(with: .opacity))
          }
          Text(detail)
            .font(Typography.caption)
            .foregroundStyle(.secondary)
            .contentTransition(.opacity)
        }
      }
      .lineLimit(1)
    }
  }
}

#if DEBUG
  #Preview("Sharing and offline") {
    VStack(alignment: .leading, spacing: Spacing.m) {
      MacRowLabel(symbol: "macstudio", name: "Studio", detail: "Sharing", dot: Palette.live, isDimmed: false)
      MacRowLabel(symbol: "laptopcomputer", name: "Old MacBook Air", detail: "Offline", dot: nil, isDimmed: true)
    }
    .padding()
  }
#endif
