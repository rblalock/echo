import SwiftUI

/// One row of a ``FormGroup``: a tile, a name with one line under it, and a control at the end.
struct FormRow<Trailing: View>: View {
  var symbol: String?
  let title: String
  var detail: String?
  @ViewBuilder let trailing: Trailing

  var body: some View {
    HStack(spacing: Spacing.m) {
      if let symbol {
        Tile(symbol: symbol, side: ControlLayout.tile, iconSize: ControlLayout.formTileIcon, shape: .square)
      }
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(title)
          .font(Typography.name)
        if let detail {
          Text(detail)
            .font(Typography.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: Spacing.s)
      trailing
    }
    .padding(.horizontal, Spacing.l)
    .padding(.vertical, Spacing.m)
    .frame(minHeight: ControlLayout.rowHeight)
    .accessibilityElement(children: .contain)
  }
}
