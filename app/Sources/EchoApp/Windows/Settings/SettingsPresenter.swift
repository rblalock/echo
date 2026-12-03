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
    preferences: PreferenceValues,
    permissions: [Permission: Bool],
    openAtLogin: Bool,
    openAtLoginFailed: Bool = false,
    problem: String?,
    reopening: Bool = false,
    version: (number: String, build: String)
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
      share: SwitchRowState(title: SettingsWords.share, detail: problem ?? SettingsWords.shareDetail, isOn: sharing),
      nameTitle: SettingsWords.nameTitle,
      name: name,
      newMacsTitle: SettingsWords.newMacs,
      newMacsDetail: SettingsWords.newMacsDetail,
      watchAndControl: SettingsWords.watchAndControl,
      onlyWatch: SettingsWords.onlyWatch,
      newMacsControl: preferences.newMacsControl,
      permissions: Permission.allCases.map {
        row($0, on: permissions[$0] ?? false, asked: preferences.asked.contains($0), reopening: reopening)
      },
      openAtLogin: SwitchRowState(
        title: SettingsWords.openAtLogin,
        detail: openAtLoginFailed ? SettingsWords.openAtLoginFailed : SettingsWords.openAtLoginDetail,
        isOn: openAtLogin
      ),
      // A Mac paired both ways is in both lists, each row with an identity of its own, as one Form holds them all.
      remembered: remembered.map { mac in
        RememberedMac(
          id: "allowed " + mac.rowID,
          name: mac.name,
          detail: mac.mayControl ? SettingsWords.canControl : SettingsWords.canWatch,
          symbol: MacSymbol.guess(mac.name),
          forgetQuestion: SettingsWords.forgetQuestion(mac.name),
          forgetDetail: SettingsWords.forgetDetail,
          forgetEvent: .forget(mac.rowID)
        )
      },
      rememberedEmpty: SettingsWords.noRemembered,
      rememberedFootnote: SettingsWords.rememberedFootnote,
      forget: SettingsWords.forget,
      opened: opened.map { mac in
        RememberedMac(
          id: "opened " + mac.rowID,
          name: mac.name,
          detail: mac.address ?? "",
          symbol: MacSymbol.guess(mac.name),
          forgetQuestion: SettingsWords.forgetQuestion(mac.name),
          forgetDetail: SettingsWords.forgetOpenedDetail,
          forgetEvent: .forgetOpened(mac.rowID)
        )
      },
      openedTitle: SettingsWords.openedTitle,
      openedEmpty: SettingsWords.noOpened,
      openedFootnote: SettingsWords.openedFootnote,
      others: others.map { mac in
        RememberedMac(id: mac.id, name: mac.name, detail: SettingsWords.otherSharing, symbol: MacSymbol.guess(mac.name))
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
      takeControlTitle: SettingsWords.takeControl,
      takeControlKeys: ViewerWords.takeBackKeys,
      keyboardFootnote: permissions[.accessibility] == true ? SettingsWords.shortcutsOn : SettingsWords.shortcutsOff,
      appName: MenuWords.title,
      version: SettingsWords.version(version.number, version.build),
      aboutNote: SettingsWords.aboutNote
    )
  }

  /// A permission's row: On, or Allow… the first time, or Open Settings once asked.
  static func row(_ permission: Permission, on: Bool, asked: Bool, reopening: Bool = false) -> PermissionRowState {
    let (symbol, title, detail) =
      switch permission {
      case .screenRecording:
        ("rectangle.dashed.badge.record", SettingsWords.screenRecording, SettingsWords.screenRecordingDetail)
      case .accessibility:
        ("cursorarrow.click", SettingsWords.accessibility, SettingsWords.accessibilityDetail)
      }
    // macOS tells a running app about Screen Recording only after it reopens, so once asked it may already be on.
    let status: PermissionRowState.Status =
      if on {
        .on(SettingsWords.on)
      } else if !asked {
        .allow(SettingsWords.allow)
      } else if permission == .screenRecording {
        reopening
          ? .reopening(SettingsWords.reopening) : .reopen(SettingsWords.reopen, settings: SettingsWords.openSettings)
      } else {
        .openSettings(SettingsWords.openSettings)
      }
    let offDetail = permission == .screenRecording ? SettingsWords.turnedDownReopen : SettingsWords.turnedDown
    return PermissionRowState(
      id: permission.rawValue,
      symbol: symbol,
      title: title,
      detail: !on && asked ? offDetail : detail,
      status: status
    )
  }
}
