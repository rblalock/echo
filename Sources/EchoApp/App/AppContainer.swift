import AppKit
import EchoHost
import EchoLink

/// Builds the app's parts once, at launch.
final class AppContainer {
  let echo: EchoController
  let preferences = Preferences(macOSKeeps: KeyCapture.macOSShortcuts())
  let permissions = PermissionWatch()
  let configuration = Configuration.live()
  /// The picture a visit shows on the main window's card, one for every visit in turn.
  let pane: PicturePane

  /// Builds the parts.
  ///
  /// - Parameter present: Brings the main window forward, where a visit shows.
  init(present: @escaping () -> Void) {
    let configuration = configuration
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
            if let releases = configuration.releases {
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
  }
}
