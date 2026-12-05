import SwiftUI

/// One row of a ``FormGroup``: a tile, a name with one line under it, and a control at the end.
struct FormRow<Trailing: View>: View {
  var symbol: String?
  let title: String
  var detail: String?
  /// Whether the line under the name says something is off, drawn in the label's colour rather than quietly.
  var detailIsWarning = false
  /// A rarer fix, quieter still, under the line.
  var hint: String?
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
            .foregroundStyle(detailIsWarning ? HierarchicalShapeStyle.primary : .secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let hint {
          Text(hint)
            .font(Typography.caption)
            .foregroundStyle(.tertiary)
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

#if DEBUG
  #Preview("With a tile and a switch") {
    @Previewable @State var on = true
    let share = PreviewStates.setup.share
    FormRow(symbol: PreviewStates.setup.shareSymbol, title: share.title, detail: share.detail) {
      Toggle(share.title, isOn: $on)
        .labelsHidden()
        .toggleStyle(.switch)
    }
    .frame(width: SettingsLayout.setupWidth)
  }

  #Preview("Off, with a hint") {
    let row = PreviewStates.accessibilityTurnedDown
    FormRow(symbol: row.symbol, title: row.title, detail: row.detail, detailIsWarning: true, hint: row.hint) {
      Button("Allow…") {}
        .buttonStyle(.capsule)
    }
    .frame(width: SettingsLayout.setupWidth)
  }
#endif
