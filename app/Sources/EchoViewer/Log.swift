import os

enum Log {
  static let viewing = Logger(subsystem: "dev.theiskaa.echo", category: "viewing")
  static let picture = Logger(subsystem: "dev.theiskaa.echo", category: "picture")
  static let files = Logger(subsystem: "dev.theiskaa.echo", category: "files")
  // Intervals for each frame's stages, for Instruments' Points of Interest.
  static let signposter = OSSignposter(subsystem: "dev.theiskaa.echo", category: .pointsOfInterest)
}
