import os

enum Log {
  static let trust = Logger(subsystem: "dev.theiskaa.echo", category: "trust")
  static let clipboard = Logger(subsystem: "dev.theiskaa.echo", category: "clipboard")
  static let link = Logger(subsystem: "dev.theiskaa.echo", category: "link")
  static let files = Logger(subsystem: "dev.theiskaa.echo", category: "files")
}
