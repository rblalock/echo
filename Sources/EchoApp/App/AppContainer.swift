import AppKit
import EchoHost
import EchoLink

/// Builds the app's parts once, at launch.
final class AppContainer {
  let updates: UpdateController
  let echo: EchoController
  let preferences = Preferences(macOSKeeps: KeyCapture.macOSShortcuts())
  let permissions = PermissionWatch()
  let configuration: Configuration
  /// The picture a visit shows on the main window's card, one for every visit in turn.
  let pane: PicturePane

  /// Builds the parts.
  ///
  /// - Parameters:
  ///   - configuration: The launch settings for this copy of Echo.
  ///   - checkUpdates: Checks for a newer version in the main window.
  ///   - present: Brings the main window forward, where a visit shows.
  init(configuration: Configuration, checkUpdates: @escaping () -> Void, present: @escaping () -> Void) {
    self.configuration = configuration
    let hidden = HiddenWindows()
    let preferences = preferences
    let pane = PicturePane(preferences: preferences, leftOut: hidden)
    self.pane = pane
    echo = EchoController(
      thisMac: Result { () throws(LinkError) in try ThisMac(configuration) },
      tailnet: .live,
      nearby: .live(skipping: configuration.localHost),
      preferences: preferences,
      hidden: hidden,
      makeViewer: { thisMac, onChange in
        let viewer = ViewerController(
          thisMac: thisMac,
          preferences: preferences,
          pane: pane,
          arriving: {
            let visit = configuration.arrivals.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            return .disk(at: visit, keeping: configuration.kept)
          },
          present: present,
          download: {
            if configuration.updateSource != nil {
              present()
              checkUpdates()
            } else if let releases = configuration.releases {
              NSWorkspace.shared.open(releases)
            }
          },
          onChange: onChange
        )
        #if DEBUG
          viewer.relay = configuration.relay
        #endif
        return viewer
      },
      arrivals: configuration.arrivals,
      kept: configuration.kept
    )
    let echo = echo
    let presence = Presence(from: .at(locked: LockWatch.isLocked, onConsole: LockWatch.isOnConsole))
    updates = UpdateController(
      configuration: configuration,
      preferences: preferences,
      transport: .live(),
      gate: SessionGate(
        isIdle: { echo.isIdle },
        isPresent: { !presence.isAway },
        close: echo.closeIfIdle,
        resume: echo.resumeAfterUpdate
      ),
      steps: .live(configuration),
      quit: { NSApplication.shared.terminate(nil) }
    )
  }
}
