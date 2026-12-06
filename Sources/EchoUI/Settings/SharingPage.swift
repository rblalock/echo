import SwiftUI

/// Sharing: This Mac's name and icon on a panel with Edit…, the switches that share it and what a new Mac may do, and
/// the permissions it needs, each with where it stands. A problem comes and goes under its switch in one soft step.
struct SharingPage: View {
  let state: SharingPageState
  let send: (SettingsEvent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: SettingsLayout.partGap) {
      hero
      FormGroup(title: state.sharingTitle, look: .card) {
        SwitchRow(row: state.share) { send(.share($0)) }
        if let problem = state.shareProblem {
          WarningRow(row: problem, send: send)
            .transition(.opacity)
        }
        FormRow(symbol: state.newMacs.symbol, title: state.newMacs.title, detail: state.newMacs.detail) {
          SegmentedCapsule(
            label: state.newMacs.title,
            items: [
              .init(value: true, title: state.newMacs.watchAndControl),
              .init(value: false, title: state.newMacs.onlyWatch),
            ],
            selected: state.newMacs.control
          ) { send(.newMacsControl($0)) }
        }
        SwitchRow(row: state.openAtLogin) { send(.openAtLogin($0)) }
        if let problem = state.openAtLoginProblem {
          WarningRow(row: problem, send: send)
            .transition(.opacity)
        }
      }
      .animation(Motion.strong(Motion.crossFade), value: state.shareProblem)
      .animation(Motion.strong(Motion.crossFade), value: state.openAtLoginProblem)
      FormGroup(title: state.permissionsTitle, look: .card) {
        ForEach(state.permissions) { permission in
          PermissionRow(row: permission, send: send)
        }
      }
    }
  }

  private var hero: some View {
    HStack(spacing: SettingsLayout.thisMacPanelGap) {
      Tile(symbol: state.symbol, side: SettingsLayout.thisMacPanelTile, iconSize: SettingsLayout.thisMacPanelSymbol)
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(state.name)
          .font(Typography.thisMacPanelName)
        Text(state.nameDetail)
          .font(Typography.cardDetail)
          .foregroundStyle(.secondary)
      }
      .lineLimit(1)
      Spacer(minLength: Spacing.s)
      Button(state.edit) { send(.editThisMac) }
        .buttonStyle(.capsule(.quiet, .small))
        .macEditor(state.editor, for: .thisMac, at: .onRow, arrowEdge: .bottom) { send(.editor($0)) }
    }
    .padding(SettingsLayout.thisMacPanelInset)
    .panelGround()
    .accessibilityElement(children: .contain)
  }
}

#if DEBUG
  #Preview("Shared, with every permission on") {
    SharingPage(state: PreviewStates.settingsSharing) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
  }

  #Preview("Permissions off, asked for, and reopening") {
    SharingPage(state: PreviewStates.settingsTurnedDown) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
  }

  #Preview("Sharing couldn't start, Open at login needs Applications, dark") {
    SharingPage(state: PreviewStates.settingsWarnings) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column)
      .background(Palette.card)
      .preferredColorScheme(.dark)
  }

  #Preview("This Mac's name and icon being changed") {
    SharingPage(state: PreviewStates.settingsEditingThisMac) { _ in }
      .padding(SettingsLayout.columnInset)
      .frame(width: SettingsLayout.column, height: SettingsLayout.size.height)
      .background(Palette.card)
  }
#endif
