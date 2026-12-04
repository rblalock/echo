import EchoLink

/// Builds the app's parts once, at launch.
final class AppContainer {
  let echo: EchoController
  let preferences = Preferences()
  let permissions = PermissionWatch()
  let configuration = Configuration.live()

  init() {
    let configuration = configuration
    echo = EchoController(
      thisMac: Result { () throws(LinkError) in try ThisMac(configuration) },
      tailnet: .live,
      nearby: .live(skipping: configuration.localHost),
      preferences: preferences,
      releases: configuration.releases,
      arrivals: configuration.arrivals,
      kept: configuration.kept
    )
  }
}
