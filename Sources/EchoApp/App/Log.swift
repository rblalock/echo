import os

nonisolated enum Log {
  static let finding = Logger(subsystem: "dev.theiskaa.echo", category: "finding")
  static let input = Logger(subsystem: "dev.theiskaa.echo", category: "input")
  static let loginItem = Logger(subsystem: "dev.theiskaa.echo", category: "login item")
  static let updates = Logger(subsystem: "dev.theiskaa.echo", category: "updates")
}
