import EchoLink
import Foundation
import SystemConfiguration

/// What the app reads from this Mac, in one place.
struct Configuration {
  /// This Mac's name, as the other Mac shows it.
  let name: String
  /// Where the paired Macs are kept.
  let pairedMacsFile: URL
  /// This Mac's local host name, such as "issbook.local", which other Macs on the network dial.
  let localHost: String?
  /// The app's version and build, as About shows them.
  let version: String
  let build: String
  /// Where this copy of Echo is, so Reopen can open it again.
  let app: URL

  static func live() -> Configuration {
    Configuration(
      name: Host.current().localizedName ?? String(localized: "Mac", comment: "This Mac's name when it has none"),
      pairedMacsFile: URL.applicationSupportDirectory
        .appending(path: "Echo", directoryHint: .isDirectory)
        .appending(path: "paired-macs.json"),
      localHost: localHost(),
      version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
      build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
      app: Bundle.main.bundleURL
    )
  }

  // The Bonjour host name, as other Macs on the network resolve it.
  private static func localHost() -> String? {
    let name = SCDynamicStoreCopyLocalHostName(nil) as String?
    return name.map { $0 + ".local" }
  }

  /// Whether the Tailscale app is installed where Echo asks it for the tailnet's Macs.
  var hasTailscale: Bool {
    Tailnet.isInstalled
  }
}
