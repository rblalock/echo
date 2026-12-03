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
