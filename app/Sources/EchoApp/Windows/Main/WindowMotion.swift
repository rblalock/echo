import AppKit

/// A window moving along a ``FramePath`` frame by frame on its screen's refresh, until it is at the frame it goes to;
/// with no time to take, it is there at once. Driven here rather than by AppKit's animator, which can set the frame at
/// once instead of moving it.
final class WindowMotion {
  private let path: FramePath
  private let started: CFTimeInterval
  private weak var window: NSWindow?
  private var link: CADisplayLink?

  /// Sets `window` off along `path`, from now.
  ///
  /// - Parameters:
  ///   - window: The window.
  ///   - path: Where it goes, and how long it takes.
  init(_ window: NSWindow, along path: FramePath) {
    self.window = window
    self.path = path
    started = CACurrentMediaTime()
    guard path.duration > 0 else {
      window.setFrame(path.to, display: true)
      return
    }
    let link = window.displayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    self.link = link
  }

  /// Leaves the window where it is, as it lands or closes.
  func stop() {
    link?.invalidate()
    link = nil
  }

  /// Puts the window back where it set off, as the way out is refused.
  func undo() {
    stop()
    window?.setFrame(path.from, display: true)
  }

  // Each frame shows where the window is by the time that frame reaches the screen.
  @objc private func step(_ link: CADisplayLink) {
    let elapsed = link.targetTimestamp - started
    if elapsed >= path.duration {
      stop()
    }
    window?.setFrame(path.frame(at: elapsed), display: true)
  }
}
