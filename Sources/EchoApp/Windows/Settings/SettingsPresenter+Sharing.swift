import EchoUI
import Foundation

/// Sharing's page, and the permission rows and the share problem Setup and the banner share.
extension SettingsPresenter {
  /// Sharing: This Mac's name and icon with Edit…, the switches with any problem under its own, and the permissions.
  static func sharingPage(
    sharing: Bool,
    name: String,
    looks: MacLooks,
    editing: MacEdit?,
    preferences: PreferenceValues,
    permissions: [Permission: Bool],
    openAtLogin: Bool,
    openAtLoginFailed: Bool,
    openAtLoginWaits: Bool,
    problem: Problem?,
    reopening: Bool,
    macOS: OperatingSystemVersion
  ) -> SharingPageState {
    SharingPageState(
      name: looks.thisMac.shownName(own: name),
      symbol: looks.thisMac.shownIcon(own: name)
        .symbol,
      nameDetail: SettingsWords.nameDetail,
      edit: NamingWords.edit,
      editor: editing.map { MacEditorPresenter.state($0, target: .thisMac) },
      sharingTitle: SettingsWords.sharing,
      share: SwitchRowState(
        title: SettingsWords.share,
        detail: SettingsWords.shareDetail,
        isOn: sharing,
        symbol: "rectangle.on.rectangle"
      ),
      shareProblem: shareProblem(problem),
      newMacs: NewMacsRowState(
        title: SettingsWords.newMacs,
        detail: SettingsWords.newMacsDetail,
        symbol: "checkmark.shield",
        watchAndControl: SettingsWords.watchAndControl,
        onlyWatch: SettingsWords.onlyWatch,
        control: preferences.newMacsControl
      ),
      openAtLogin: SwitchRowState(
        title: SettingsWords.openAtLogin,
        detail: SettingsWords.openAtLoginDetail,
        isOn: openAtLogin,
        symbol: "power"
      ),
      openAtLoginProblem: loginProblem(failed: openAtLoginFailed, waits: openAtLoginWaits),
      permissionsTitle: SettingsWords.permissions,
      permissions: Permission.allCases.map {
        row(
          $0,
          on: permissions[$0] ?? false,
          asked: preferences.asked.contains($0),
          reopening: reopening,
          macOS: macOS
        )
      }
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

  /// What keeps Open at login from working, as its own row under the switch: a change macOS refused, mostly for a copy
  /// run from outside Applications, or one that waits for approval in Login Items.
  static func loginProblem(failed: Bool, waits: Bool) -> WarningRowState? {
    if failed {
      WarningRowState(
        text: SettingsWords.needsApplications,
        action: RowAction(title: SettingsWords.showInFinder, event: .showInFinder)
      )
    } else if waits {
      WarningRowState(
        text: SettingsWords.loginWaits,
        action: RowAction(title: SettingsWords.openLoginItems, event: .openLoginItems)
      )
    } else {
      nil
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
}
