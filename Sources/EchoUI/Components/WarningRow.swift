import SwiftUI

/// A problem as its own row under the switch it belongs to: a warning, one line, and the step that fixes it.
struct WarningRow: View {
  let row: WarningRowState
  let send: (SettingsEvent) -> Void
  /// Whether it sits among tiled rows in a ``FormGroup``: the warning takes a tile's width, so the line starts under
  /// the names, and the row pads and sizes as a ``FormRow``. In a grouped `Form`, the form does both.
  var tiled = false

  var body: some View {
    HStack(spacing: Spacing.m) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: ControlLayout.warningSymbol))
        .symbolRenderingMode(.multicolor)
        .frame(width: tiled ? ControlLayout.tile : nil)
        .accessibilityHidden(true)
      Text(row.text)
        .font(Typography.small)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Spacing.s)
      if let action = row.action {
        Button(action.title) { send(action.event) }
          .buttonStyle(.capsule)
      }
    }
    .padding(.horizontal, tiled ? Spacing.l : 0)
    .padding(.vertical, tiled ? Spacing.m : 0)
    .frame(minHeight: tiled ? ControlLayout.rowHeight : nil)
    .accessibilityElement(children: .contain)
  }
}

#if DEBUG
  #Preview("Under the share switch, in Setup") {
    let setup = PreviewStates.setupCantListen
    FormGroup(separator: SettingsLayout.setupSeparator) {
      FormRow(symbol: setup.shareSymbol, title: setup.share.title, detail: setup.share.detail) {
        Toggle(setup.share.title, isOn: .constant(false))
          .labelsHidden()
          .toggleStyle(.switch)
          .controlSize(.small)
      }
      if let problem = setup.shareProblem {
        WarningRow(row: problem, send: { _ in }, tiled: true)
      }
    }
    .padding()
    .frame(width: SettingsLayout.setupWidth)
  }

  #Preview("In a grouped form, dark") {
    Form {
      Section {
        Toggle(isOn: .constant(true)) {
          Text(PreviewStates.settingsWarnings.openAtLogin.title)
          Text(PreviewStates.settingsWarnings.openAtLogin.detail ?? "")
        }
        .toggleStyle(.switch)
        if let problem = PreviewStates.settingsWarnings.openAtLoginProblem {
          WarningRow(row: problem) { _ in }
        }
      }
    }
    .formStyle(.grouped)
    .frame(width: SettingsLayout.width - SettingsLayout.sidebar)
    .preferredColorScheme(.dark)
  }
#endif
