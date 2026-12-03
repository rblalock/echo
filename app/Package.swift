// swift-tools-version: 6.2
import PackageDescription

// Levels, enforced by each target's dependencies: Wire and UI (0), Link (1), Host and Viewer (2), the app (3).
let concurrency: [SwiftSetting] = [
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
]
// Shipped code marks every unsafe expression; tests call C APIs freely and never ship.
let nonisolated = concurrency + [.defaultIsolation(nil), .strictMemorySafety()]
let mainActor = concurrency + [.defaultIsolation(MainActor.self), .strictMemorySafety()]
let tests = concurrency + [.defaultIsolation(nil)]

let package = Package(
  name: "Echo",
  platforms: [.macOS(.v26)],
  products: [
    .library(name: "EchoUI", targets: ["EchoUI"]),
  ],
  targets: [
    .target(name: "EchoWire", swiftSettings: nonisolated),
    .target(name: "EchoUI", swiftSettings: nonisolated),
    .testTarget(
      name: "EchoWireTests",
      dependencies: ["EchoWire"],
      resources: [.copy("Fixtures")],
      swiftSettings: tests
    ),
    .testTarget(name: "EchoUITests", dependencies: ["EchoUI"], swiftSettings: tests),
  ],
  swiftLanguageModes: [.v6]
)
