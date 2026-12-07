import SwiftUI

/// Settings… and Quit, as menu items with their shortcuts.
struct PanelMenuRow: View {
  let title: String
  let keys: String
  let shortcut: KeyEquivalent?
  let isLit: Bool
  let hover: (Bool) -> Void
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack {
        Text(title)
          .font(Typography.body)
        Spacer()
        Text(keys)
          .font(Typography.small)
          .tracking(PanelLayout.shortcutTracking)
          .foregroundStyle(.tertiary)
      }
      .padding(.horizontal, PanelLayout.rowPadding)
      .frame(height: PanelLayout.menuRow)
    }
    .buttonStyle(RowButtonStyle(isLit: isLit, radius: Radius.menuRow))
    .keyboardShortcut(shortcut.map { KeyboardShortcut($0) })
    .onHover(perform: hover)
  }
}

#if DEBUG
  #Preview("Lit") {
    let panel = PreviewStates.panelInUse
    PanelMenuRow(
      title: panel.settings,
      keys: panel.settingsKeys,
      shortcut: panel.settingsKey,
      isLit: true,
      hover: { _ in }
    ) {}
    .frame(width: PanelLayout.width)
    .padding()
  }
#endif
