import Foundation

@testable import EchoApp

extension Configuration {
  /// A copy of Echo at build 1, at `app` or in a temporary folder, with `source` for its updates; nothing is read from
  /// this Mac.
  static func fixture(source: UpdateSource?, at app: URL? = nil, build: String = "1") -> Self {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    return Configuration(
      name: "Studio",
      pairedMacsFile: folder.appending(path: "paired-macs.json"),
      pairedMacsLock: folder.appending(path: "paired-macs.lock"),
      arrivals: folder.appending(path: "Arriving", directoryHint: .isDirectory),
      kept: folder.appending(path: "Dropped", directoryHint: .isDirectory),
      localHost: nil,
      version: "1.0.0",
      build: build,
      app: app ?? folder.appending(path: "Echo.app", directoryHint: .isDirectory),
      releases: nil,
      updateSource: source,
      tailscaleDownload: nil,
      tailscaleApp: folder.appending(path: "Tailscale.app", directoryHint: .isDirectory),
      macOS: OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
    )
  }
}
