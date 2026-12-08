import EchoLink
import Foundation
import SystemConfiguration

/// What the app reads from this Mac, in one place.
struct Configuration {
  /// Echo's bundle identifier, which every copy and every update carries.
  nonisolated static let bundleID = "dev.theiskaa.echo"
  /// The argument a copy opened to finish an update is given, before the update's identifier.
  nonisolated static let updateArgument = "--echo-update"

  /// This Mac's name, as the other Mac shows it.
  let name: String
  /// Where a copy of the paired Macs is kept for older builds of Echo, which read only the file.
  let pairedMacsFile: URL
  /// The lock every copy of Echo running as this person takes to change the paired Macs.
  let pairedMacsLock: URL
  /// Where files another Mac drops on this one arrive, before they go where they were let go; emptied at launch and
  /// as each session ends.
  let arrivals: URL
  /// Where files another Mac dropped on this one stay once handed over, as an app that took them reads them later by
  /// their path; each drop goes after a week.
  let kept: URL
  /// This Mac's local host name, such as "home.local", which other Macs on the network dial.
  let localHost: String?
  /// The app's version, as About shows it.
  let version: String
  /// The app's build, as About shows it and an update is checked against: a whole number, as text.
  let build: String
  /// Where this copy of Echo is, so Reopen can open it again, and an update replaces it.
  let app: URL
  /// The update this copy was opened to finish, if any, from ``updateArgument``.
  var updateLaunchID: UUID?
  /// Where a newer Echo is downloaded by hand, for a build that can't update itself.
  let releases: URL?
  /// Where this copy's updates come from and who signs them; nil for a build that names none.
  var updateSource: UpdateSource?
  /// Where Tailscale is downloaded.
  let tailscaleDownload: URL?
  /// The Tailscale app, where Echo asks it for the tailnet's Macs.
  let tailscaleApp: URL
  /// This Mac's macOS, which names some permissions differently.
  let macOS: OperatingSystemVersion
  #if DEBUG
    /// Where a debug build dials every visit instead, named in `ECHO_RELAY` as `host:port`.
    private(set) var relay: Relay?
  #endif

  static func live() -> Configuration {
    var configuration = Configuration(
      name: Host.current().localizedName ?? String(localized: "Mac", comment: "This Mac's name when it has none"),
      pairedMacsFile: URL.applicationSupportDirectory
        .appending(path: "Echo", directoryHint: .isDirectory)
        .appending(path: "paired-macs.json"),
      pairedMacsLock: URL.temporaryDirectory
        .appending(path: "dev.theiskaa.echo.paired-macs.lock"),
      arrivals: URL.applicationSupportDirectory
        .appending(path: "Echo", directoryHint: .isDirectory)
        .appending(path: "Arriving", directoryHint: .isDirectory),
      kept: URL.applicationSupportDirectory
        .appending(path: "Echo", directoryHint: .isDirectory)
        .appending(path: "Dropped", directoryHint: .isDirectory),
      localHost: localHost(),
      version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
      build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
      app: Bundle.main.bundleURL,
      releases: URL(string: "https://github.com/theiskaa/echo/releases"),
      updateSource: UpdateSource(
        address: Bundle.main.object(forInfoDictionaryKey: "EchoUpdateFeedURL") as? String,
        publicKey: Bundle.main.object(forInfoDictionaryKey: "EchoUpdatePublicKey") as? String,
        team: Bundle.main.object(forInfoDictionaryKey: "EchoTeamIdentifier") as? String
      ),
      tailscaleDownload: URL(string: "https://tailscale.com/download/mac"),
      tailscaleApp: URL(filePath: "/Applications/Tailscale.app", directoryHint: .isDirectory),
      macOS: ProcessInfo.processInfo.operatingSystemVersion
    )
    let arguments = ProcessInfo.processInfo.arguments
    if let flag = arguments.firstIndex(of: updateArgument), arguments.indices.contains(flag + 1) {
      configuration.updateLaunchID = UUID(uuidString: arguments[flag + 1])
    }
    #if DEBUG
      configuration.relay = ProcessInfo.processInfo.environment["ECHO_RELAY"].flatMap(Relay.init)
    #endif
    return configuration
  }

  // The Bonjour host name, as other Macs on the network resolve it.
  private static func localHost() -> String? {
    let name = SCDynamicStoreCopyLocalHostName(nil) as String?
    return name.map { $0 + ".local" }
  }

  /// Whether this copy runs from where macOS moves a downloaded app it hasn't seen moved, which it throws away later:
  /// a drag from it would list a copy that soon isn't there.
  var isTranslocated: Bool {
    Self.isTranslocated(app)
  }

  /// Whether a copy of Echo at `app` runs translocated.
  ///
  /// - Parameter app: Where it runs from.
  /// - Returns: Whether it is in macOS's translocation folder.
  nonisolated static func isTranslocated(_ app: URL) -> Bool {
    app.path(percentEncoded: false)
      .contains("/AppTranslocation/")
  }

  /// Whether the Tailscale app is installed where Echo asks it for the tailnet's Macs.
  var hasTailscale: Bool {
    Tailnet.isInstalled
  }
}
