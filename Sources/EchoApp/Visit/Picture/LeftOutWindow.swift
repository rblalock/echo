import AppKit
import EchoHost

/// The window a visit shows in, left out of the picture this Mac shares while it does, so another Mac's screen never
/// goes on to a Mac watching this one; put back only once nothing of it is on the screen.
final class LeftOutWindow: NSObject {
  // The refreshes the window waits before going back: the first one after the pane hid can still be drawing it, and
  // by the next the screen shows it hidden.
  private static let refreshes = 2

  private let leftOut: HiddenWindows
  private weak var window: NSWindow?
  private var number: Int?
  private var puttingBack: CADisplayLink?
  private var waited = 0

  /// Creates it, leaving nothing out yet.
  ///
  /// - Parameter leftOut: Where windows are left out of the picture this Mac shares.
  init(_ leftOut: HiddenWindows) {
    self.leftOut = leftOut
  }

  /// Leaves `window` out, before a visit shows in it; putting it back from the last visit is called off.
  ///
  /// - Parameter window: The window, if it has one yet.
  func leaveOut(_ window: NSWindow?) {
    stopPuttingBack()
    guard let window else {
      return
    }
    self.window = window
    number = window.windowNumber
    leftOut.hide(window.windowNumber)
  }

  /// Puts the window back once its screen has shown what the visit left hidden, a refresh after the one the hiding may
  /// still be drawn in; a visit beginning meanwhile calls it off, as its window stays left out. A window not on screen,
  /// whose refreshes don't come, goes back at once.
  func putBack() {
    guard number != nil else {
      return
    }
    guard let window, window.isVisible else {
      putBackNow()
      return
    }
    stopPuttingBack()
    let link = window.displayLink(target: self, selector: #selector(refreshed))
    link.add(to: .main, forMode: .common)
    puttingBack = link
  }

  @objc private func refreshed(_ link: CADisplayLink) {
    waited += 1
    if waited >= Self.refreshes {
      putBackNow()
    }
  }

  private func putBackNow() {
    stopPuttingBack()
    if let number {
      leftOut.unhide(number)
    }
    number = nil
  }

  private func stopPuttingBack() {
    puttingBack?.invalidate()
    puttingBack = nil
    waited = 0
  }
}
