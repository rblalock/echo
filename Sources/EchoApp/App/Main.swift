import AppKit

/// Echo starts as a plain AppKit app: a menu bar item and the windows its controllers open.
@main
enum Main {
  static func main() {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    // The application holds its delegate weakly.
    withExtendedLifetime(delegate) {
      application.run()
    }
  }
}
