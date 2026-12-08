import AppKit
import EchoUI

/// What Setup and Settings do with the person's choices.
struct SettingsHandler {
  let echo: EchoController
  let preferences: Preferences
  let permissions: PermissionWatch
  let loginItem: LoginItemState
  let configuration: Configuration
  let guide: GuideController
  /// Records the control shortcut, in Settings.
  let shortcut: ShortcutRecorder

  /// Does what the person chose.
  ///
  /// - Parameters:
  ///   - event: The choice.
  ///   - origin: The window it came from, which the permission guide counts for and comes back to.
  func handle(_ event: SettingsEvent, from origin: GuideMark.Origin) {
    switch event {
    case .share(let on):
      echo.send(.share(on))
    case .newMacsControl(let on):
      preferences.newMacsControl = on
    case .allow(let id):
      guard let permission = Permission(rawValue: id) else {
        return
      }
      // The guide, never macOS's own prompt: the prompt lists Echo switched off, where dragging it in again may not
      // turn it on.
      preferences.noteAsked(permission)
      guide.open(permission, from: origin)
    case .reopen:
      reopen()
    case .openAtLogin(let on):
      loginItem.set(on)
    case .openLoginItems:
      loginItem.openApproval()
    case .forget(let id):
      echo.send(.forget(id: id))
    case .forgetOpened(let id):
      echo.send(.forgetOpened(id: id))
    case .showStats(let on):
      preferences.showStats = on
    case .checksForUpdates(let on):
      preferences.checksForUpdates = on
    case .systemShortcuts(let on):
      preferences.systemShortcuts = on
    case .recordShortcut:
      shortcut.toggle()
    case .resetShortcut:
      shortcut.reset()
    case .getTailscale:
      if let download = configuration.tailscaleDownload {
        NSWorkspace.shared.open(download)
      }
    case .openTailscale:
      NSWorkspace.shared.openApplication(at: configuration.tailscaleApp, configuration: NSWorkspace.OpenConfiguration())
    case .showInFinder:
      NSWorkspace.shared.activateFileViewerSelecting([configuration.app])
    case .choose, .toggleSidebar, .editThisMac, .editor:
      // The window's own: Settings keeps its section, its sidebar and the draft of this Mac's name and icon.
      break
    }
  }

  /// Reopens Echo, so it sees Screen Recording turned on: once, and not while an update closed it, as a second click,
  /// or another Reopen's, while Echo reopens would open a second copy.
  func reopen() {
    guard !echo.isClosed else {
      return
    }
    echo.beginReopen()
    Reopen.now(configuration.app) { [echo] in
      await echo.letGoForReopen()
    } failed: { [echo] in
      echo.reopenFailed()
    }
  }
}
