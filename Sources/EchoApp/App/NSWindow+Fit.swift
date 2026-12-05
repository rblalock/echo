import AppKit
import QuartzCore

extension NSWindow {
  /// Resizes the window around content that changed size, keeping its top edge, in step with the content's own motion
  /// on the strong curve. It follows that motion under Reduce Motion too: the content drops its travel and scale there
  /// itself, and a window that snapped would cut the content off or leave a gap mid-change. A resize that comes mid-way
  /// takes over from where the window is.
  ///
  /// - Parameters:
  ///   - size: The content's new size.
  ///   - keepingRight: Whether the right edge stays, as for a card at the screen's right, else the left.
  ///   - duration: The content's motion, in seconds.
  func fit(_ size: NSSize, keepingRight: Bool = false, over duration: Double) {
    var target = frame
    let content = frameRect(forContentRect: NSRect(origin: .zero, size: size))
    target.origin.y += target.height - content.height
    if keepingRight {
      target.origin.x += target.width - content.width
    }
    target.size = content.size
    // A window already at its size isn't animated, which would hold off a move meanwhile.
    guard Rounding.differs(target.width, frame.width) || Rounding.differs(target.height, frame.height) else {
      return
    }
    // A window that draws nothing of its own, as a card's, grows at once, unseen, so the content setting off on its
    // ease-out is never cut off at an edge still on its way; it shrinks in step, staying around the content meanwhile.
    let grows = target.height > frame.height || target.width > frame.width
    NSAnimationContext.runAnimationGroup { context in
      context.duration = grows && !isOpaque ? 0 : duration
      context.timingFunction = .strong
      let animator = animator()
      animator.setFrame(target, display: true)
    }
  }
}
