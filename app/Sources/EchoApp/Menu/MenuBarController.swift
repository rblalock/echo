import AppKit
import EchoUI
import Observation
import SwiftUI

/// The menu bar item: the glyph, which follows what Echo is doing, and the panel a click opens.
final class MenuBarController: NSObject {
  private let echo: EchoController
  private let openSettings: () -> Void
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let hosting: CardHostingView<PanelView>
  private let panel: CardWindow
  private var glyph: GlyphState?
  private var clicks: [Any] = []
  private var resigning: (any NSObjectProtocol)?
  private var openings = 0
  // Open from the person's view: false from the moment it starts fading out, so a click then opens it again.
  private var isOpen = false
  private var motion: (any NSObjectProtocol)?
  private var resizing: Task<Void, Never>?
  private var contents: Following?
  // The app the person was in, which gets the keyboard back when the panel closes.
  private var previous: NSRunningApplication?
  private weak var glyphWindow: NSWindow?

  /// Creates the item and shows the glyph.
  ///
  /// - Parameters:
  ///   - echo: The app's state.
  ///   - openSettings: Opens Settings.
  init(echo: EchoController, openSettings: @escaping () -> Void) {
    self.echo = echo
    self.openSettings = openSettings
    hosting = CardHostingView(rootView: PanelView(state: echo.panel, opening: 0) { _ in })
    hosting.sizingOptions = [.intrinsicContentSize]
    panel = CardWindow(content: Self.pinnedToTop(hosting))
    super.init()
    item.button?.setAccessibilityLabel(MenuWords.title)
    item.button?.target = self
    item.button?.action = #selector(toggle)
    // The glyph follows Echo always; the panel's contents only while it is open.
    follow { [echo] in
      echo.glyph
    } apply: { [weak self] in
      self?.show($0)
    }
    // Reduce Motion is followed live: the glyph breathes, or holds still, as the setting is now.
    motion = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, let glyph = self.glyph else {
          return
        }
        self.show(glyph, again: true)
      }
    }
  }

  @objc private func toggle() {
    if isOpen {
      close()
    } else {
      open()
    }
  }

  private func open() {
    echo.lookForMacs()
    // Unsafe: AppKit declares a view's window unowned(unsafe); it is read once, on the main actor, while the status
    // item's button is on screen.
    guard let button = item.button, let window = unsafe button.window else {
      return
    }
    glyphWindow = window
    let below = window.convertToScreen(button.convert(button.bounds, to: nil))
    guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(below) }) else {
      return
    }
    openings += 1
    isOpen = true
    contents = follow { [echo] in
      echo.panel
    } apply: { [weak self] in
      self?.draw($0)
    }
    // Measured with this opening's contents, which the following just drew.
    let size = hosting.fittingSize
    let visible = screen.visibleFrame
    let x = min(
      max(below.midX - size.width / 2, visible.minX + PanelLayout.below),
      visible.maxX - size.width - PanelLayout.below
    )
    panel.setFrame(
      NSRect(x: x, y: below.minY - PanelLayout.below - size.height, width: size.width, height: size.height),
      display: true
    )
    // Through the animator, so a close still fading is overtaken rather than left to finish at nothing.
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0
      panel.animator().alphaValue = 1
    }
    // Echo becomes active so the panel keeps the keyboard for its arrows, Return and Esc: a panel that doesn't
    // loses it at once. It closes on a click anywhere else and when Echo stops being active, as after ⌘Tab, and
    // the app the person was in gets the keyboard back.
    let front = NSWorkspace.shared.frontmostApplication
    previous = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
    NSApplication.shared.activate()
    panel.makeKeyAndOrderFront(nil)
    watchClicks()
    resigning = NotificationCenter.default.addObserver(
      forName: NSApplication.didResignActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.previous = nil
        self?.close()
      }
    }
  }

  // A click anywhere but the panel closes it: in another app, or in one of Echo's windows. The glyph's own click
  // toggles it.
  private func watchClicks() {
    let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: mask,
      handler: { [weak self] _ in
        // A click in another app gives it the keyboard: Echo hands nothing back over it.
        MainActor.assumeIsolated {
          self?.previous = nil
          self?.close()
        }
      }
    ) {
      clicks.append(global)
    }
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        guard let self, event.window !== self.panel, event.window !== self.glyphWindow else {
          return event
        }
        self.close()
        return event
      }
    ) {
      clicks.append(local)
    }
  }

  // Fades out; an opening during the fade keeps the panel.
  private func close() {
    guard isOpen else {
      return
    }
    isOpen = false
    contents?.stop()
    contents = nil
    clicks.forEach(NSEvent.removeMonitor)
    clicks = []
    if let resigning {
      NotificationCenter.default.removeObserver(resigning)
    }
    resigning = nil
    let opening = openings
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.panelClose
      panel.animator().alphaValue = 0
    } completionHandler: {
      MainActor.assumeIsolated {
        guard self.openings == opening else {
          return
        }
        self.panel.orderOut(nil)
        let others = NSApplication.shared.windows.contains { $0 !== self.panel && $0.isVisible && $0.canBecomeMain }
        // Only while Echo still has the keyboard: if the person went elsewhere meanwhile, that's where they are.
        if !others, NSApplication.shared.isActive {
          self.previous?.activate()
        }
        self.previous = nil
      }
    }
  }

  private func handle(_ event: PanelEvent) {
    switch event {
    case .share(let on):
      echo.send(.share(on))
    case .stop:
      echo.send(.endSession)
    case .open(let id):
      close()
      echo.open(id)
    case .settings:
      close()
      openSettings()
    case .quit:
      NSApplication.shared.terminate(nil)
    case .close:
      close()
    }
  }

  private func draw(_ state: PanelState) {
    hosting.rootView = PanelView(state: state, opening: openings) { [weak self] in self?.handle($0) }
    if panel.isVisible {
      track(hosting.fittingSize.height)
    }
  }

  // The card keeps to the top of the window, under the menu bar, at its own height: the window may be taller while
  // the card shrinks, and the card is drawn whole meanwhile.
  private static func pinnedToTop(_ card: NSView) -> NSView {
    let container = NSView()
    card.translatesAutoresizingMaskIntoConstraints = false
    card.setContentHuggingPriority(.required, for: .vertical)
    container.addSubview(card)
    NSLayoutConstraint.activate([
      card.topAnchor.constraint(equalTo: container.topAnchor),
      card.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      card.trailingAnchor.constraint(equalTo: container.trailingAnchor),
    ])
    return container
  }

  // The card animates its own height, kept to the window's top: the window grows at once, clear below the card until
  // it fills it, and shrinks once the card has, so the card is never cut off mid-motion.
  private func track(_ height: CGFloat) {
    resizing?.cancel()
    if height > panel.frame.height {
      fit(height)
    }
    // Unstructured: waits for the card's motion, then fits the window and its shadow to it; a newer change cancels it.
    resizing = Task { [weak self] in
      guard (try? await Task.sleep(for: .seconds(Motion.panelChange))) != nil, let self else {
        return
      }
      self.fit(height)
      self.panel.invalidateShadow()
    }
  }

  private func fit(_ height: CGFloat) {
    guard height.isFinite, height > 0 else {
      return
    }
    var frame = panel.frame
    frame.origin.y += frame.height - height
    frame.size.height = height
    panel.setFrame(frame, display: true)
  }

  private func show(_ state: GlyphState, again: Bool = false) {
    guard state != glyph || again, let button = item.button else {
      return
    }
    glyph = state
    button.image = MenuGlyph.image(state)
    button.setAccessibilityValue(state.spoken)
    button.wantsLayer = true
    // Breathing stops from wherever it was, not with a jump to full.
    if let layer = button.layer, layer.animation(forKey: Self.breathing) != nil {
      let now = layer.presentation()?.opacity ?? 1
      layer.removeAnimation(forKey: Self.breathing)
      let settle = CABasicAnimation(keyPath: "opacity")
      settle.fromValue = now
      settle.toValue = 1
      settle.duration = Motion.glyphSettle
      settle.timingFunction = .strong
      layer.add(settle, forKey: nil)
    }
    button.alphaValue = 1
    guard state == .connecting else {
      return
    }
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      button.alphaValue = Motion.breatheStill
      return
    }
    let breathe = CABasicAnimation(keyPath: "opacity")
    breathe.fromValue = 1
    breathe.toValue = Motion.breatheLow
    breathe.duration = Motion.breath
    breathe.autoreverses = true
    breathe.repeatCount = .infinity
    breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    button.layer?.add(breathe, forKey: Self.breathing)
  }

  private static let breathing = "breathe"
}
