import EchoUI

/// What Setup and Settings do with the person's choices.
struct SettingsHandler {
  let echo: EchoController
  let preferences: Preferences
  let permissions: PermissionWatch
  let loginItem: LoginItemState
  let configuration: Configuration

  func handle(_ event: SettingsEvent) {
    switch event {
    case .share(let on):
      echo.send(.share(on))
    case .newMacsControl(let on):
      preferences.newMacsControl = on
    case .allow(let id):
      guard let permission = Permission(rawValue: id) else {
        return
      }
      preferences.noteAsked(permission)
      permission.ask()
      permissions.refresh()
    case .openSettings(let id):
      let permission = Permission(rawValue: id)
      permission?.openSettings()
    case .reopen:
      // Once: a second click, or the other row's, while Echo reopens would open a second copy.
      guard !echo.reopening else {
        return
      }
      echo.beginReopen()
      Reopen.now(configuration.app) { [echo] in
        await echo.letGoForReopen()
      } failed: { [echo] in
        echo.reopenFailed()
      }
    case .openAtLogin(let on):
      loginItem.set(on)
    case .forget(let id):
      echo.send(.forget(id: id))
    case .forgetOpened(let id):
      echo.send(.forgetOpened(id: id))
    case .showStats(let on):
      preferences.showStats = on
    case .systemShortcuts(let on):
      preferences.systemShortcuts = on
    }
  }
}
