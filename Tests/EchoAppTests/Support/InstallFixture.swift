import Foundation
import Testing

@testable import EchoApp

/// An installed Echo at build 10 with a copy of build 11 staged beside it, in a temporary folder.
enum InstallFixture {
  /// Runs `check` with the staged copy, and removes everything after.
  static func withInstall(_ check: (StagedUpdate) async throws -> Void) async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? manager.removeItem(at: root) }
    let folder = root.appending(path: "stage", directoryHint: .isDirectory)
    let installed = root.appending(path: "Echo.app", directoryHint: .isDirectory)
    let candidate = folder.appending(path: "Echo.app", directoryHint: .isDirectory)
    try manager.createDirectory(
      at: folder,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: UpdateFiles.privateMode]
    )
    for (app, build) in [(installed, "10"), (candidate, "11")] {
      let contents = app.appending(path: "Contents", directoryHint: .isDirectory)
      try manager.createDirectory(at: contents, withIntermediateDirectories: true)
      let data = try PropertyListEncoder()
        .encode(["CFBundleShortVersionString": "1.0.0", "CFBundleVersion": build])
      try data.write(to: contents.appending(path: "Info.plist"))
    }
    try await check(StagedUpdate(folder: folder, candidate: candidate, installed: installed, previousBuild: "10"))
  }

  /// The build of the app at `url`.
  static func build(at url: URL) throws -> String? {
    let bytes = try Data(contentsOf: url.appending(path: "Contents/Info.plist"))
    return try PropertyListDecoder()
      .decode([String: String].self, from: bytes)["CFBundleVersion"]
  }

  /// The previous copy a set-aside journal kept beside `installed`.
  static func preservedBackup(beside installed: URL) throws -> URL {
    let siblings = try FileManager.default.contentsOfDirectory(
      at: installed.deletingLastPathComponent(),
      includingPropertiesForKeys: nil
    )
    let preserved = try #require(siblings.first { $0.lastPathComponent.hasPrefix(".Echo-previous-update-") })
    return preserved.appending(path: "Echo.app")
  }
}
