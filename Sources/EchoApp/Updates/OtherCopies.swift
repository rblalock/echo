import AppKit

/// The other copies of Echo running in this account, as the system lists running apps.
enum OtherCopies {
  /// Returns once no copy of Echo but this one runs in this account, or once cancelled: woken by the system's list of
  /// running apps as it changes, never by asking again and again.
  static func gone() async {
    let (changes, changed) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let watch = NSWorkspace.shared.observe(\.runningApplications, options: [.initial, .new]) { _, _ in
      changed.yield()
    }
    defer { watch.invalidate() }
    for await _ in changes where !running() {
      return
    }
  }

  private static func running() -> Bool {
    let own = ProcessInfo.processInfo.processIdentifier
    return NSRunningApplication.runningApplications(withBundleIdentifier: Configuration.bundleID)
      .contains { $0.processIdentifier != own && !$0.isTerminated }
  }
}
