import SwiftUI

/// The rows of one Settings pane, as a grouped form: every row is a switch, a menu, a status or a Mac.
struct SettingsPaneView: View {
  let pane: SettingsPane
  let state: SettingsState
  let send: (SettingsEvent) -> Void
  // The Mac Forget was clicked for, while its question is up.
  @State private var forgetting: RememberedMac?

  var body: some View {
    switch pane {
    case .sharing:
      Form {
        Section {
          switchRow(state.share) { send(.share($0)) }
          if let problem = state.shareProblem {
            WarningRow(row: problem, send: send)
          }
          tileRow(symbol: state.nameSymbol, title: state.name, detail: state.nameDetail) {
            Button(state.editName) { send(.editThisMac) }
              .buttonStyle(.capsule)
              .macEditor(state.editor, for: .thisMac, at: .onRow, arrowEdge: .trailing) { send(.editor($0)) }
          }
          Picker(selection: Binding(get: { state.newMacsControl }, set: { send(.newMacsControl($0)) })) {
            Text(state.watchAndControl)
              .tag(true)
            Text(state.onlyWatch)
              .tag(false)
          } label: {
            Text(state.newMacsTitle)
            Text(state.newMacsDetail)
          }
        }
        Section {
          ForEach(state.permissions) { permission in
            tileRow(
              symbol: permission.symbol,
              title: permission.title,
              detail: permission.detail,
              detailIsWarning: permission.isWarning,
              hint: permission.hint
            ) {
              PermissionStatus(row: permission, send: send)
            }
          }
        }
        Section {
          switchRow(state.openAtLogin) { send(.openAtLogin($0)) }
          if let problem = state.openAtLoginProblem {
            WarningRow(row: problem, send: send)
          }
        }
      }
      .formStyle(.grouped)
      .animation(Motion.strong(Motion.crossFade), value: state.shareProblem)
      .animation(Motion.strong(Motion.crossFade), value: state.openAtLoginProblem)
    case .macs:
      Form {
        forgettable(state.remembered, title: state.rememberedTitle, empty: state.rememberedEmpty) {
          footnote(state.rememberedFootnote)
        }
        forgettable(state.opened, title: state.openedTitle, empty: state.openedEmpty) {
          footnote(state.openedFootnote)
        }
        Section(state.othersTitle) {
          if state.others.isEmpty {
            Text(state.othersEmpty)
              .foregroundStyle(.secondary)
          }
          ForEach(state.others) { mac in
            tileRow(symbol: mac.symbol, title: mac.name, detail: mac.detail) { EmptyView() }
          }
        }
      }
      .formStyle(.grouped)
      .confirmationDialog(
        forgetting?.forgetQuestion ?? "",
        isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }),
        presenting: forgetting
      ) { mac in
        if let event = mac.forgetEvent {
          Button(state.forget, role: .destructive) { send(event) }
        }
      } message: { mac in
        Text(mac.forgetDetail)
      }
      .animation(Motion.strong(Motion.crossFade), value: state.others)
      .animation(Motion.strong(Motion.crossFade), value: state.remembered)
      .animation(Motion.strong(Motion.crossFade), value: state.opened)
    case .picture:
      Form {
        Section {
          switchRow(state.showStats) { send(.showStats($0)) }
        }
      }
      .formStyle(.grouped)
    case .keyboard:
      Form {
        Section {
          switchRow(state.systemShortcuts) { send(.systemShortcuts($0)) }
          shortcutRow(state.takeControl)
        } footer: {
          footnote(state.keyboardFootnote)
        }
      }
      .formStyle(.grouped)
    case .about:
      about
    }
  }

  private var about: some View {
    VStack(spacing: 0) {
      AppIconArt(side: SettingsLayout.aboutIcon)
      Text(state.appName)
        .font(Typography.aboutTitle)
        .padding(.top, SettingsLayout.aboutGap)
      Text(state.version)
        .font(Typography.small)
        .foregroundStyle(.secondary)
      Text(state.aboutNote)
        .font(Typography.small)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, SettingsLayout.aboutNoteGap)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // A list of Macs each with Forget, which asks first.
  private func forgettable(
    _ macs: [RememberedMac],
    title: String,
    empty: String,
    @ViewBuilder footer: () -> some View
  ) -> some View {
    Section {
      if macs.isEmpty {
        Text(empty)
          .foregroundStyle(.secondary)
      }
      ForEach(macs) { mac in
        tileRow(symbol: mac.symbol, title: mac.name, detail: mac.detail) {
          Button(state.forget) { forgetting = mac }
            .buttonStyle(.capsule)
        }
      }
    } header: {
      Text(title)
    } footer: {
      footer()
    }
  }

  private func shortcutRow(_ row: ShortcutRowState) -> some View {
    LabeledContent {
      HStack(spacing: Spacing.s) {
        if let reset = row.reset {
          Button(reset) { send(.resetShortcut) }
            .buttonStyle(.capsule)
        }
        ShortcutField(keys: row.keys, isRecording: row.isRecording, label: row.recordLabel) {
          send(.recordShortcut)
        }
      }
    } label: {
      Text(row.title)
      if let detail = row.detail {
        Text(detail)
      }
    }
    .animation(Motion.strong(Motion.crossFade), value: row)
  }

  private func switchRow(_ row: SwitchRowState, set: @escaping (Bool) -> Void) -> some View {
    Toggle(isOn: Binding(get: { row.isOn }, set: { set($0) })) {
      Text(row.title)
      if let detail = row.detail {
        Text(detail)
      }
    }
    .toggleStyle(.switch)
  }

  private func tileRow<Trailing: View>(
    symbol: String,
    title: String,
    detail: String,
    detailIsWarning: Bool = false,
    hint: String? = nil,
    @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    // Not LabeledContent: in a grouped form it sets the control on the first line of text, so a button sat high beside
    // a name and its detail. The tile and the control both sit centred on the two lines, as System Settings' do.
    HStack(spacing: Spacing.m) {
      Tile(symbol: symbol, side: SettingsLayout.settingsTile, iconSize: ControlLayout.tileIcon, shape: .square)
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(title)
        Text(detail)
          .font(Typography.caption)
          .foregroundStyle(detailIsWarning ? HierarchicalShapeStyle.primary : .secondary)
        if let hint {
          Text(hint)
            .font(Typography.caption)
            .foregroundStyle(.tertiary)
        }
      }
      Spacer(minLength: Spacing.s)
      trailing()
    }
    .accessibilityElement(children: .contain)
  }

  private func footnote(_ text: String) -> some View {
    Text(text)
      .font(Typography.caption)
      .foregroundStyle(.secondary)
  }
}

#if DEBUG
  #Preview("Sharing") {
    SettingsPaneView(pane: .sharing, state: PreviewStates.settings) { _ in }
      .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
  }

  #Preview("Sharing, permissions turned down") {
    SettingsPaneView(pane: .sharing, state: PreviewStates.settingsTurnedDown) { _ in }
      .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
  }

  #Preview("Sharing, with both problems") {
    SettingsPaneView(pane: .sharing, state: PreviewStates.settingsWarnings) { _ in }
      .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
  }

  #Preview("Sharing, with both problems, dark") {
    SettingsPaneView(pane: .sharing, state: PreviewStates.settingsWarnings) { _ in }
      .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
      .preferredColorScheme(.dark)
  }

  #Preview("Macs") {
    SettingsPaneView(pane: .macs, state: PreviewStates.settings) { _ in }
      .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
  }

  #Preview("Keyboard, recording and with another shortcut") {
    HStack(spacing: 0) {
      ForEach([PreviewStates.settingsRecording, PreviewStates.settingsOwnShortcut], id: \.takeControl.keys) { state in
        SettingsPaneView(pane: .keyboard, state: state) { _ in }
          .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
      }
    }
  }

  #Preview("Picture, Keyboard and About") {
    HStack(spacing: 0) {
      ForEach([SettingsPane.picture, .keyboard, .about], id: \.self) { pane in
        SettingsPaneView(pane: pane, state: PreviewStates.settings) { _ in }
          .frame(width: SettingsLayout.width - SettingsLayout.sidebar, height: SettingsLayout.height)
      }
    }
  }
#endif
