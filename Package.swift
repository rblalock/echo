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
    .executable(name: "Echo", targets: ["EchoApp"]),
    .library(name: "EchoUI", targets: ["EchoUI"]),
  ],
  targets: [
    .target(name: "EchoWire", swiftSettings: nonisolated),
    .target(name: "EchoUI", swiftSettings: nonisolated),
    .target(name: "EchoLink", dependencies: ["EchoWire"], swiftSettings: nonisolated),
    .target(name: "EchoHost", dependencies: ["EchoWire", "EchoLink"], swiftSettings: nonisolated),
    .target(name: "EchoViewer", dependencies: ["EchoWire", "EchoLink"], swiftSettings: nonisolated),
    .executableTarget(
      name: "EchoApp",
      dependencies: ["EchoUI", "EchoLink", "EchoHost", "EchoViewer"],
      swiftSettings: mainActor
    ),
    .target(
      name: "EchoTestSupport",
      dependencies: ["EchoLink"],
      path: "Tests/EchoTestSupport",
      swiftSettings: tests
    ),
    .testTarget(
      name: "EchoWireTests",
      dependencies: ["EchoWire"],
      resources: [.copy("Fixtures")],
      swiftSettings: tests
    ),
    .testTarget(name: "EchoUITests", dependencies: ["EchoUI"], swiftSettings: tests),
    .testTarget(
      name: "EchoLinkTests",
      dependencies: ["EchoLink", "EchoWire", "EchoTestSupport"],
      swiftSettings: tests
    ),
    .testTarget(
      name: "EchoHostTests",
      dependencies: ["EchoHost", "EchoLink", "EchoTestSupport"],
      swiftSettings: tests
    ),
    .testTarget(
      name: "EchoViewerTests",
      dependencies: ["EchoViewer", "EchoLink", "EchoTestSupport"],
      swiftSettings: tests
    ),
    .testTarget(
      name: "EchoAppTests",
      dependencies: [
        "EchoApp", "EchoLink", "EchoHost", "EchoViewer", "EchoWire", "EchoUI",
        "EchoTestSupport",
      ],
      swiftSettings: tests
    ),
    .testTarget(
      name: "EchoSessionTests",
      dependencies: ["EchoHost", "EchoViewer", "EchoLink", "EchoTestSupport"],
      swiftSettings: tests
    ),
  ],
  swiftLanguageModes: [.v6]
)
