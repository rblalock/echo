import AppKit
import EchoUI
import QuartzCore

/// Shows and hides a card with a short fade: in a little slower than out, on the strong ease-out. A fade that a newer
/// show or hide overtakes doesn't finish.
final class CardFade {
  private let window: NSWindow
  private var changes = 0

  init(_ window: NSWindow) {
    self.window = window
  }

  /// Brings the card in front of other windows without taking the keyboard.
  func show() {
    changes += 1
    guard !window.isVisible || window.alphaValue < 1 else {
      return
    }
    if !window.isVisible {
      window.alphaValue = 0
    }
    window.orderFrontRegardless()
    fade(to: 1, over: Motion.cardIn)
  }

  /// Fades the card out, then takes it off the screen.
  func hide() {
    changes += 1
    let change = changes
    guard window.isVisible else {
      return
    }
    fade(to: 0, over: Motion.cardOut) { [weak self] in
      if self?.changes == change {
        self?.window.orderOut(nil)
      }
    }
  }

  /// Changes what the card shows: one on the screen fades out, changes and fades back in, so new content never snaps
  /// in over the old at a new size; one off the screen changes and fades in. A newer show or hide overtakes it before
  /// the change, which then never happens.
  ///
  /// - Parameter change: What changes the card's content and frame.
  func swap(_ change: @escaping @MainActor () -> Void) {
    changes += 1
    let mine = changes
    guard window.isVisible, window.alphaValue > 0 else {
      change()
      show()
      return
    }
    fade(to: 0, over: Motion.cardOut) { [weak self] in
      guard let self, self.changes == mine else {
        return
      }
      change()
      self.fade(to: 1, over: Motion.cardIn)
    }
  }

  /// Takes the card off the screen at once, with the keyboard if it had it: a card the person clicked never keeps the
  /// keyboard for what it shows next.
  func drop() {
    changes += 1
    window.orderOut(nil)
    window.alphaValue = 0
  }

  private func fade(to alpha: CGFloat, over duration: Double, then: @escaping @MainActor () -> Void = {}) {
    NSAnimationContext.runAnimationGroup { context in
      context.duration = duration
      context.timingFunction = .strong
      window.animator().alphaValue = alpha
    } completionHandler: {
      MainActor.assumeIsolated(then)
    }
  }
}
