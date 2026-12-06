import SwiftUI

/// One row of a ``FormGroup``: a tile, a name with one line under it, and a control at the end, in the group's look.
struct FormRow<Trailing: View>: View {
  var symbol: String?
  let title: String
  var detail: String?
  /// Whether the line under the name says something is off, drawn in the label's colour rather than quietly.
  var detailIsWarning = false
  /// A rarer fix, quieter still, under the line.
  var hint: String?
  @ViewBuilder let trailing: Trailing
  @Environment(\.formLook) private var look

  var body: some View {
    HStack(spacing: FormLook.rowGap) {
      if let symbol {
        Tile(symbol: symbol, side: look.tile, iconSize: ControlLayout.formTileIcon, shape: look.tileShape)
      }
      VStack(alignment: .leading, spacing: look.detailGap) {
        Text(title)
          .font(Typography.name)
        if let detail {
          Text(detail)
            .font(look.detail)
            .foregroundStyle(detailIsWarning ? HierarchicalShapeStyle.primary : .secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let hint {
          Text(hint)
            .font(look.detail)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: Spacing.s)
      trailing
    }
    .padding(look.rowInset)
    .frame(minHeight: look.rowHeight)
    .accessibilityElement(children: .contain)
  }
}

#if DEBUG
  #Preview("With a tile and a switch, on the window and on the card") {
    @Previewable @State var on = true
    let share = PreviewStates.setup.share
    VStack(spacing: 0) {
      ForEach([FormLook.window, .card], id: \.self) { look in
        FormRow(symbol: PreviewStates.setup.shareSymbol, title: share.title, detail: share.detail) {
          Toggle(share.title, isOn: $on)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .environment(\.formLook, look)
        .frame(width: SettingsLayout.setupWidth)
      }
    }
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
