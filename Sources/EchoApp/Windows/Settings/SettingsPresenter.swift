import EchoLink
import EchoUI
import Foundation

/// Settings' state, and the permission rows Setup shares. Every section's page is made each time, from values already
/// read, so turning to a section changes only which page shows.
enum SettingsPresenter {
  /// Settings.
  ///
  /// - Parameters:
  ///   - session: The window's own state: the section, the sidebar, the window buttons and this Mac's name and icon
  ///     while they are changed here.
  ///   - sharing: Whether this Mac is shared.
  ///   - name: This Mac's own name.
  ///   - macs: The paired Macs.
  ///   - others: The Macs found that are neither paired nor allowed here.
  ///   - looks: The names and icons shown, with this Mac's as the editor shows them while it is open.
  ///   - preferences: The person's choices.
  ///   - recording: Whether the control shortcut is being recorded.
  ///   - typed: What the last key typed while recording did.
  ///   - permissions: Whether each permission is on.
  ///   - openAtLogin: Whether Echo opens at login.
  ///   - openAtLoginFailed: Whether the last change to it didn't take.
  ///   - openAtLoginWaits: Whether it is on but waits for approval in System Settings.
  ///   - problem: What went wrong, if anything.
  ///   - reopening: Whether Echo is reopening.
  ///   - version: The app's version and build.
  ///   - updates: Whether this build can update itself.
  ///   - macOS: The version of macOS, which names the permissions.
  /// - Returns: What Settings draws.
  static func state(
    session: SettingsSession,
    sharing: Bool,
    name: String,
    macs: [PairedMac],
    others: [ListedMac] = [],
    looks: MacLooks = MacLooks(),
    preferences: PreferenceValues,
    recording: Bool = false,
    typed: ShortcutRecorder.Outcome? = nil,
    permissions: [Permission: Bool],
    openAtLogin: Bool,
    openAtLoginFailed: Bool = false,
    openAtLoginWaits: Bool = false,
    problem: Problem?,
    reopening: Bool = false,
    version: (number: String, build: String),
    updates: Bool,
    macOS: OperatingSystemVersion
  ) -> SettingsState {
    let pages = SettingsSection.allCases.map { section in
      let content: SettingsContent =
        switch section {
        case .sharing:
          .sharing(
            sharingPage(
              sharing: sharing,
              name: name,
              looks: looks,
              editing: session.editing,
              preferences: preferences,
              permissions: permissions,
              openAtLogin: openAtLogin,
              openAtLoginFailed: openAtLoginFailed,
              openAtLoginWaits: openAtLoginWaits,
              problem: problem,
              reopening: reopening,
              macOS: macOS
            )
          )
        case .macs:
          .macs(macsPage(macs: macs, others: others, looks: looks))
        case .picture:
          .picture(picturePage(preferences))
        case .keyboard:
          .keyboard(
            keyboardPage(
              preferences,
              recording: recording,
              typed: typed,
              accessibility: permissions[.accessibility] == true,
              macOS: macOS
            )
          )
        case .about:
          .about(
            AboutPageState(
              name: MenuWords.title,
              version: SettingsWords.version(version.number, version.build),
              note: SettingsWords.aboutNote,
              checksForUpdates: updates
                ? SwitchRowState(
                  title: SettingsWords.checksForUpdates,
                  detail: SettingsWords.checksForUpdatesDetail,
                  isOn: preferences.checksForUpdates,
                  symbol: "arrow.triangle.2.circlepath"
                ) : nil
            )
          )
        }
      return SettingsPage(section: section, title: title(section), lead: lead(section), content: content)
    }
    return SettingsState(
      sidebar: SettingsSidebarState(
        mode: session.sidebar,
        toggle: SidebarToggleState(
          show: MainWords.showSidebar,
          hide: MainWords.hideSidebar,
          keys: MenuKeys.sidebar.shown
        ),
        thisMac: ThisMacSummary(
          name: looks.thisMac.shownName(own: name),
          symbol: looks.thisMac.shownIcon(own: name)
            .symbol,
          status: sharing ? SettingsWords.thisMacSharing : SettingsWords.thisMacNotShared,
          isSharing: sharing
        ),
        sections: SettingsSection.allCases.map { SettingsSectionRow(section: $0, title: title($0)) },
        selected: session.section,
        label: SettingsWords.sections,
        version: SettingsWords.appVersion(version.number)
      ),
      title: SettingsWords.title,
      sectionTitle: title(session.section),
      pages: pages,
      windowButtons: session.windowButtons
    )
  }

  // A section's name, in the sidebar, the title band and at the top of its page.
  private static func title(_ section: SettingsSection) -> String {
    switch section {
    case .sharing: SettingsWords.sharing
    case .macs: SettingsWords.macs
    case .picture: SettingsWords.picture
    case .keyboard: SettingsWords.keyboard
    case .about: SettingsWords.about
    }
  }

  // What a section is for, under its title; About says nothing more than its page does.
  private static func lead(_ section: SettingsSection) -> String? {
    switch section {
    case .sharing: SettingsWords.sharingLead
    case .macs: SettingsWords.macsLead
    case .picture: SettingsWords.pictureLead
    case .keyboard: SettingsWords.keyboardLead
    case .about: nil
    }
  }

  /// Macs: the Macs allowed to open this one, those this one opens, and the others found, each in the names and
  /// icons chosen. A Mac paired both ways is in both lists, under an identity of its own in each.
  static func macsPage(macs: [PairedMac], others: [ListedMac], looks: MacLooks) -> MacsPageState {
    let allowed = macs.filter(\.mayConnectHere)
      .map { mac in
        let look = looks.look(of: mac)
        let shown = look.shownName(own: mac.name)
        return RememberedMac(
          id: "allowed " + mac.rowID,
          name: shown,
          detail: mac.mayControl ? SettingsWords.canControl : SettingsWords.canWatch,
          symbol: look.shownIcon(own: mac.name)
            .symbol,
          forgetQuestion: SettingsWords.forgetQuestion(shown),
          forgetDetail: SettingsWords.forgetDetail,
          forgetEvent: .forget(mac.rowID)
        )
      }
    let opened = macs.compactMap { mac in
      mac.address.map { address in
        let look = looks.look(of: mac)
        let shown = look.shownName(own: mac.name)
        return RememberedMac(
          id: "opened " + mac.rowID,
          name: shown,
          detail: address,
          symbol: look.shownIcon(own: mac.name)
            .symbol,
          forgetQuestion: SettingsWords.forgetQuestion(shown),
          forgetDetail: SettingsWords.forgetOpenedDetail,
          forgetEvent: .forgetOpened(mac.rowID)
        )
      }
    }
    let found = others.map { mac in
      let look = looks.look(of: mac)
      return RememberedMac(
        id: mac.id,
        name: look.shownName(own: mac.name),
        detail: SettingsWords.otherSharing,
        symbol: look.shownIcon(own: mac.name)
          .symbol
      )
    }
    return MacsPageState(
      allowed: MacListState(
        title: SettingsWords.rememberedTitle,
        macs: allowed,
        empty: SettingsWords.noRemembered,
        footnote: SettingsWords.rememberedFootnote
      ),
      opened: MacListState(
        title: SettingsWords.openedTitle,
        macs: opened,
        empty: SettingsWords.noOpened,
        footnote: SettingsWords.openedFootnote
      ),
      others: MacListState(title: SettingsWords.othersTitle, macs: found, empty: SettingsWords.noOthers, footnote: nil),
      forget: SettingsWords.forget
    )
  }

  private static func picturePage(_ preferences: PreferenceValues) -> PicturePageState {
    PicturePageState(
      title: SettingsWords.whileWatching,
      showStats: SwitchRowState(
        title: SettingsWords.showStats,
        detail: SettingsWords.showStatsDetail,
        isOn: preferences.showStats,
        symbol: "waveform.path.ecg"
      )
    )
  }

  /// Keyboard: the control shortcut as keys, or while it records, what to type and why the last key typed did
  /// nothing; and the switch for system shortcuts, with whether Accessibility here lets them go.
  static func keyboardPage(
    _ preferences: PreferenceValues,
    recording: Bool,
    typed: ShortcutRecorder.Outcome?,
    accessibility: Bool,
    macOS: OperatingSystemVersion
  ) -> KeyboardPageState {
    let shortcut = preferences.controlShortcut
    let standard = ControlShortcut.standard
    let permission = Permission.accessibility.title(on: macOS)
    return KeyboardPageState(
      shortcut: ShortcutCardState(
        keys: recording ? [SettingsWords.typeShortcut] : shortcut.keys,
        spoken: recording ? SettingsWords.typeShortcut : shortcut.shown,
        isRecording: recording,
        title: SettingsWords.takeControl,
        detail: recording ? recordingDetail(typed) : nil,
        change: recording ? SettingsWords.cancel : SettingsWords.changeShortcut,
        reset: shortcut == standard || recording ? nil : SettingsWords.useShortcut(standard.shown)
      ),
      title: SettingsWords.whileControlling,
      systemShortcuts: SwitchRowState(
        title: SettingsWords.systemShortcuts,
        detail: SettingsWords.systemShortcutsDetail,
        isOn: preferences.systemShortcuts,
        symbol: "keyboard"
      ),
      footnote: accessibility ? SettingsWords.shortcutsOn(permission) : SettingsWords.shortcutsOff(permission)
    )
  }

  // Under the keys while it records: why the last key typed did nothing, else what to type.
  private static func recordingDetail(_ typed: ShortcutRecorder.Outcome?) -> String {
    switch typed {
    case .refused(let shortcut, let refusal):
      SettingsWords.shortcutRefused(refusal, keys: shortcut.shown)
    case .typesNothing:
      SettingsWords.typesNothing
    case .stop, .kept, nil:
      SettingsWords.typeShortcutDetail
    }
  }
}
