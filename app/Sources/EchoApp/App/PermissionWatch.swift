import AppKit
import Observation

/// Where each permission stands, read again whenever Echo becomes active and whenever macOS says Accessibility
/// changed, while Setup or Settings is open: their rows update by themselves when the person comes back from System
/// Settings, with nothing polled.
@Observable
final class PermissionWatch {
  private(set) var states: [Permission: Bool] = [:]
  @ObservationIgnored private var watchers = 0
  @ObservationIgnored private var observers: [(NotificationCenter, any NSObjectProtocol)] = []
  @ObservationIgnored private var settling: Task<Void, Never>?

  init() {
    refresh()
  }

  /// Starts following while a window that shows permissions is open.
  func begin() {
    watchers += 1
    refresh()
    guard observers.isEmpty else {
      return
    }
    let local = NotificationCenter.default
    let distributed = DistributedNotificationCenter.default()
    observers = [
      (
        local,
        local.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) {
          [weak self] _ in MainActor.assumeIsolated { self?.refresh() }
        }
      ),
      (
        distributed,
        distributed.addObserver(forName: .accessibilityChanged, object: nil, queue: .main) {
          [weak self] _ in MainActor.assumeIsolated { self?.settle() }
        }
      ),
    ]
  }

  /// Stops once no such window is open.
  func end() {
    watchers = max(0, watchers - 1)
    guard watchers == 0 else {
      return
    }
    for (center, observer) in observers {
      center.removeObserver(observer)
    }
    observers = []
    settling?.cancel()
    settling = nil
  }

  // macOS's notice can come a moment before Accessibility reads as changed: read again a few times, until it does.
  private func settle() {
    settling?.cancel()
    let before = states
    // Unstructured: a few reads a moment apart, cancelled by the next notice or once no window watches.
    settling = Task { [weak self] in
      for _ in 0..<AccessibilityNotice.tries {
        guard let self, !Task.isCancelled else {
          return
        }
        self.refresh()
        guard self.states == before else {
          return
        }
        try? await Task.sleep(for: AccessibilityNotice.every)
      }
    }
  }

  /// Reads every permission now.
  func refresh() {
    let now = Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, $0.isOn) })
    if now != states {
      states = now
    }
  }
}
