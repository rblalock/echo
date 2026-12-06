import EchoLink
import EchoUI
import Foundation

/// Settings' state, and the permission rows Setup shares.
enum SettingsPresenter {
  /// Settings.
  static func state(
    sharing: Bool,
    name: String,
    macs: [PairedMac],
    others: [ListedMac] = [],
    looks: MacLooks = MacLooks(),
    editing: MacEdit? = nil,
    preferences: PreferenceValues,
    recording: Bool = false,
    typed: ShortcutRecorder.Outcome? = nil,
    permissions: [Permission: Bool],
    openAtLogin: Bool,
    openAtLoginFailed: Bool = false,
    problem: Problem?,
    reopening: Bool = false,
    version: (number: String, build: String),
    macOS: OperatingSystemVersion
  ) -> SettingsState {
    let remembered = macs.filter(\.mayConnectHere)
    let opened = macs.filter { $0.address != nil }
    return SettingsState(
      paneTitles: [
        .sharing: SettingsWords.sharing,
        .macs: SettingsWords.macs,
        .picture: SettingsWords.picture,
        .keyboard: SettingsWords.keyboard,
        .about: SettingsWords.about,
      ],
      share: SwitchRowState(title: SettingsWords.share, detail: SettingsWords.shareDetail, isOn: sharing),
      shareProblem: shareProblem(problem),
      name: looks.thisMac.shownName(own: name),
      nameSymbol: looks.thisMac.shownIcon(own: name)
        .symbol,
      nameDetail: NamingWords.othersSee,
      editName: NamingWords.edit,
      editor: editing.map { MacEditorPresenter.state($0, target: .thisMac) },
      newMacsTitle: SettingsWords.newMacs,
      newMacsDetail: SettingsWords.newMacsDetail,
      watchAndControl: SettingsWords.watchAndControl,
      onlyWatch: SettingsWords.onlyWatch,
      newMacsControl: preferences.newMacsControl,
      permissions: Permission.allCases.map {
        row(
          $0,
          on: permissions[$0] ?? false,
          asked: preferences.asked.contains($0),
          reopening: reopening,
          macOS: macOS
        )
      },
      openAtLogin: SwitchRowState(
        title: SettingsWords.openAtLogin,
        detail: SettingsWords.openAtLoginDetail,
        isOn: openAtLogin
      ),
      // macOS refuses a login item mostly for a copy run from outside Applications.
      openAtLoginProblem: openAtLoginFailed
        ? WarningRowState(
          text: SettingsWords.needsApplications,
          action: RowAction(title: SettingsWords.showInFinder, event: .showInFinder)
        )
        : nil,
      // A Mac paired both ways is in both lists, each row with an identity of its own, as one Form holds them all.
      remembered: remembered.map { mac in
        let look = looks.look(of: mac)
        return RememberedMac(
          id: "allowed " + mac.rowID,
          name: look.shownName(own: mac.name),
          detail: mac.mayControl ? SettingsWords.canControl : SettingsWords.canWatch,
          symbol: look.shownIcon(own: mac.name).symbol,
          forgetQuestion: SettingsWords.forgetQuestion(look.shownName(own: mac.name)),
          forgetDetail: SettingsWords.forgetDetail,
          forgetEvent: .forget(mac.rowID)
        )
      },
      rememberedEmpty: SettingsWords.noRemembered,
      rememberedFootnote: SettingsWords.rememberedFootnote,
      forget: SettingsWords.forget,
      opened: opened.map { mac in
        let look = looks.look(of: mac)
        return RememberedMac(
          id: "opened " + mac.rowID,
          name: look.shownName(own: mac.name),
          detail: mac.address ?? "",
          symbol: look.shownIcon(own: mac.name).symbol,
          forgetQuestion: SettingsWords.forgetQuestion(look.shownName(own: mac.name)),
          forgetDetail: SettingsWords.forgetOpenedDetail,
          forgetEvent: .forgetOpened(mac.rowID)
        )
      },
      openedTitle: SettingsWords.openedTitle,
      openedEmpty: SettingsWords.noOpened,
      openedFootnote: SettingsWords.openedFootnote,
      others: others.map { mac in
        let look = looks.look(of: mac)
        return RememberedMac(
          id: mac.id,
          name: look.shownName(own: mac.name),
          detail: SettingsWords.otherSharing,
          symbol: look.shownIcon(own: mac.name).symbol
        )
      },
      othersTitle: SettingsWords.othersTitle,
      rememberedTitle: SettingsWords.rememberedTitle,
      othersEmpty: SettingsWords.noOthers,
      showStats: SwitchRowState(
        title: SettingsWords.showStats,
        detail: SettingsWords.showStatsDetail,
        isOn: preferences.showStats
      ),
      systemShortcuts: SwitchRowState(
        title: SettingsWords.systemShortcuts,
        detail: SettingsWords.systemShortcutsDetail,
        isOn: preferences.systemShortcuts
      ),
      takeControl: shortcutRow(preferences.controlShortcut, recording: recording, typed: typed),
      keyboardFootnote: keyboardFootnote(on: permissions[.accessibility] == true, macOS: macOS),
      appName: MenuWords.title,
      version: SettingsWords.version(version.number, version.build),
      aboutNote: SettingsWords.aboutNote
    )
  }

  /// A permission's row, named as System Settings names it: On, or Allow…, with Reopen beside it for Screen
  /// Recording once asked. Asked and still off, it says so in one line, with the rarer fix as a hint.
  static func row(
    _ permission: Permission,
    on: Bool,
    asked: Bool,
    reopening: Bool = false,
    macOS: OperatingSystemVersion
  ) -> PermissionRowState {
    let (symbol, detail, offDetail) =
      switch permission {
      case .screenRecording:
        ("rectangle.dashed.badge.record", SettingsWords.screenRecordingDetail, SettingsWords.offReopen)
      case .accessibility:
        ("cursorarrow.click", SettingsWords.accessibilityDetail, SettingsWords.off)
      }
    let turnedDown = !on && asked
    return PermissionRowState(
      id: permission.rawValue,
      symbol: symbol,
      title: permission.title(on: macOS),
      detail: turnedDown ? offDetail : detail,
      hint: turnedDown ? SettingsWords.alreadyOn : nil,
      isWarning: turnedDown,
      status: status(permission, on: on, asked: asked, reopening: reopening)
    )
  }

  /// Where a permission stands, with the words of its control: On, or Allow…, with Reopen beside it for Screen
  /// Recording once asked, as macOS tells a running app about Screen Recording only after it reopens, so once asked it
  /// may already be on.
  static func status(
    _ permission: Permission,
    on: Bool,
    asked: Bool,
    reopening: Bool
  ) -> PermissionRowState.Status {
    if on {
      .on(SettingsWords.on)
    } else if permission == .screenRecording, asked {
      reopening ? .reopening(SettingsWords.reopening) : .reopen(SettingsWords.reopen, allow: SettingsWords.allow)
    } else {
      .allow(SettingsWords.allow)
    }
  }

  /// What went wrong, as its own row under the share switch: Try Again where sharing couldn't start, else the
  /// problem's sentence alone.
  static func shareProblem(_ problem: Problem?) -> WarningRowState? {
    guard let problem else {
      return nil
    }
    return switch problem {
    case .link(.cantListen):
      WarningRowState(
        text: SettingsWords.sharingCouldntStart,
        action: RowAction(title: SettingsWords.tryAgain, event: .share(true))
      )
    default:
      WarningRowState(text: problem.description, action: nil)
    }
  }

  // The control shortcut, or while it records, what to type, or why the last key typed did nothing.
  private static func shortcutRow(
    _ shortcut: ControlShortcut,
    recording: Bool,
    typed: ShortcutRecorder.Outcome?
  ) -> ShortcutRowState {
    let standard = ControlShortcut.standard
    return ShortcutRowState(
      title: SettingsWords.takeControl,
      detail: recording ? recordingDetail(typed) : nil,
      keys: recording ? SettingsWords.typeShortcut : shortcut.capped,
      isRecording: recording,
      recordLabel: SettingsWords.recordShortcut,
      reset: shortcut == standard || recording ? nil : SettingsWords.useShortcut(standard.shown)
    )
  }

  // Under the shortcut while it records: why the last key typed did nothing, else what to type.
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

  private static func keyboardFootnote(on: Bool, macOS: OperatingSystemVersion) -> String {
    let name = Permission.accessibility.title(on: macOS)
    return on ? SettingsWords.shortcutsOn(name) : SettingsWords.shortcutsOff(name)
  }
}
