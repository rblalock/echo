import AppKit
import EchoUI
import SwiftUI

/// The ghost's window: see-through and click-through, over System Settings and the guide, never taking focus. It
/// shows ``DragGhostView`` from the guide's icon into System Settings' list, hides while the person points at the
/// icon or drags it, and rests once its loops for a shape of the guide are spent. It lives and dies with the guide.
final class DragGhost {
  /// Where Echo lands in System Settings' window, as shares of its width from the left and of its height from the
  /// top: past the sidebar, in the upper part of the list (for Screen Recording, the top one of its two).
  static let landing = CGPoint(x: 0.62, y: 0.38)

  /// The guide's icon, where the ghost starts.
  weak var source: NSView?
  private let panel: NSPanel
  private let hosting: NSHostingView<DragGhostView>
  private var path: DragGhostPath?
  // Whether the person points at the icon or drags it.
  private var busy = false
  private var budget = DemonstrationBudget()

  init() {
    hosting = NSHostingView(rootView: DragGhostView(path: nil))
    panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
    panel.setAccessibilityElement(false)
    panel.contentView = hosting
  }

  /// Shows the ghost from the guide's icon into System Settings' window, or hides it.
  ///
  /// - Parameters:
  ///   - settings: System Settings' window frame, in AppKit's coordinates; nil hides the ghost.
  ///   - card: The guide's window, which holds the icon.
  func show(into settings: CGRect?, from card: CardWindow) {
    guard let settings, !busy, let source, card.isVisible, card.alphaValue > 0 else {
      return hide()
    }
    let now = Date.now
    if path == nil {
      guard !budget.isSpent else {
        return
      }
      budget.appear(at: now)
    }
    let start = path?.start ?? now
    guard budget.allows(at: now, loopStart: start) else {
      return hide()
    }
    let icon = card.convertToScreen(source.convert(source.bounds, to: nil))
    let (area, next) = Self.path(icon: icon, settings: settings, card: card.card, start: start)
    if panel.frame != area {
      panel.setFrame(area, display: false)
    }
    if path != next {
      path = next
      hosting.rootView = DragGhostView(path: next)
    }
    if !panel.isVisible {
      panel.orderFront(nil)
    }
  }

  /// The overlay's frame, over both windows and past their edges, and the ghost's path in it, from the middle of the
  /// guide's icon to where Echo lands, measured from the overlay's top left.
  ///
  /// - Parameters:
  ///   - icon: The guide's icon, on screen.
  ///   - settings: System Settings' window frame.
  ///   - card: The guide's frame.
  ///   - start: When the ghost's loop began.
  /// - Returns: The overlay's frame, and the path.
  static func path(icon: CGRect, settings: CGRect, card: CGRect, start: Date) -> (CGRect, DragGhostPath) {
    let target = CGPoint(
      x: settings.minX + settings.width * landing.x,
      y: settings.maxY - settings.height * landing.y
    )
    let area = settings.union(card)
      .insetBy(dx: -GuideLayout.ghostMargin, dy: -GuideLayout.ghostMargin)
    let local = { (point: CGPoint) in CGPoint(x: point.x - area.minX, y: area.maxY - point.y) }
    return (area, DragGhostPath(from: local(CGPoint(x: icon.midX, y: icon.midY)), to: local(target), start: start))
  }

  /// A new shape of the guide to show the way for: its loops start again.
  func restart() {
    hide()
    budget = DemonstrationBudget()
  }

  /// Hides the ghost; nothing draws while it hides.
  func hide() {
    budget.disappear(at: .now)
    if path != nil {
      path = nil
      hosting.rootView = DragGhostView(path: nil)
    }
    if panel.isVisible {
      panel.orderOut(nil)
    }
  }

  /// The person points at the icon or drags it, or stopped: the ghost steps aside meanwhile.
  ///
  /// - Parameter busy: Whether they do now.
  func pause(_ busy: Bool) {
    self.busy = busy
    if busy {
      hide()
    }
  }
}
