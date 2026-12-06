import SwiftUI

/// A problem as its own row under the switch it belongs to, in a ``FormGroup``: a warning in a tile's width, so the
/// line starts under the names, one line, and the step that fixes it.
struct WarningRow: View {
  let row: WarningRowState
  let send: (SettingsEvent) -> Void
  @Environment(\.formLook) private var look

  var body: some View {
    HStack(spacing: FormLook.rowGap) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: ControlLayout.warningSymbol))
        .symbolRenderingMode(.multicolor)
        .frame(width: look.tile)
        .accessibilityHidden(true)
      Text(row.text)
        .font(Typography.small)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Spacing.s)
      if let action = row.action {
        Button(action.title) { send(action.event) }
          .buttonStyle(.capsule(look.button, .small))
      }
    }
    .padding(look.rowInset)
    .frame(minHeight: look.rowHeight)
    .accessibilityElement(children: .contain)
  }
}

#if DEBUG
  #Preview("Under the share switch, on the window and on the card") {
    let setup = PreviewStates.setupCantListen
    VStack(spacing: Spacing.l) {
      ForEach([FormLook.window, .card], id: \.self) { look in
        FormGroup(look: look) {
          FormRow(symbol: setup.shareSymbol, title: setup.share.title, detail: setup.share.detail) {
            Toggle(setup.share.title, isOn: .constant(false))
              .labelsHidden()
              .toggleStyle(.switch)
              .controlSize(.small)
          }
          if let problem = setup.shareProblem {
            WarningRow(row: problem) { _ in }
          }
        }
      }
    }
    .padding()
    .frame(width: SettingsLayout.setupWidth)
  }
#endif
