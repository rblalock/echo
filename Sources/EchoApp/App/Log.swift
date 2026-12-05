import os

enum Log {
  static let finding = Logger(subsystem: "dev.theiskaa.echo", category: "finding")
  static let input = Logger(subsystem: "dev.theiskaa.echo", category: "input")
  static let loginItem = Logger(subsystem: "dev.theiskaa.echo", category: "login item")
}
