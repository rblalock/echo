import AppKit
import EchoUI
import SwiftUI

/// The menu bar item: the glyph, which follows what Echo is doing, and the panel a click opens.
final class MenuBarController: NSObject {
  private static let breathing = "breathe"

  private let echo: EchoController
  private let openSettings: (SettingsPane?) -> Void
  private let openSetup: () -> Void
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
  private var contents: Following?
  // The app the person was in, which gets the keyboard back when the panel closes.
  private var previous: NSRunningApplication?
  private weak var glyphWindow: NSWindow?

  /// Creates the item and shows the glyph.
  ///
  /// - Parameters:
  ///   - echo: The app's state.
  ///   - openSettings: Opens Settings, at a pane if one is given.
  ///   - openSetup: Opens Setup.
  init(echo: EchoController, openSettings: @escaping (SettingsPane?) -> Void, openSetup: @escaping () -> Void) {
    self.echo = echo
    self.openSettings = openSettings
    self.openSetup = openSetup
    hosting = CardHostingView(rootView: PanelView(state: echo.panel, opening: 0) { _ in })
    hosting.sizingOptions = [.intrinsicContentSize]
    panel = CardWindow(content: hosting.pinnedToTop(), top: PanelLayout.below)
    super.init()
    hosting.resized = { [weak self] in
      self?.fit($0)
    }
    putAway()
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
    guard let (window, below) = button else {
      return
    }
    glyphWindow = window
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
    panel.setCard(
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
    panel.isPutAway = false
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
  // toggles it, so it is left to that: on macOS 27 it comes as a click outside Echo, and closing on it there had the
  // toggle open the panel again at once.
  private func watchClicks() {
    let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        // Outside the app, a click's place is on the screen.
        let place = event.locationInWindow
        // A click in another app gives it the keyboard: Echo hands nothing back over it.
        MainActor.assumeIsolated {
          guard let self, self.button?.frame.contains(place) != true else {
            return
          }
          self.previous = nil
          self.close()
        }
      }
    ) {
      clicks.append(global)
    }
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        // A click in the shadow beside the card is a click outside it.
        guard let self, !self.panel.holds(event), event.window !== self.glyphWindow else {
          return event
        }
        self.close()
        return event
      }
    ) {
      clicks.append(local)
    }
  }

  // The glyph's button's window and its place on the screen; nil while it isn't shown.
  private var button: (window: NSWindow, frame: NSRect)? {
    // Unsafe: AppKit declares a view's window unowned(unsafe); it is read on the main actor, while the status item's
    // button is on screen, and not kept past the call that asked.
    guard let button = item.button, let window = unsafe button.window else {
      return nil
    }
    return (window, window.convertToScreen(button.convert(button.bounds, to: nil)))
  }

  // The closed panel stays on the screen unseen, taking no clicks, so an opening only shows it. Liquid Glass plays its
  // appearing spring each time its window comes on screen: the card grew in, overshot a pixel and settled back as
  // every opening's first quarter second. Here it plays unseen, as Echo starts and after each closing.
  private func putAway() {
    if panel.frame.isEmpty {
      // A size, so the glass draws now: one coming in at its first opening would still play its spring then.
      panel.setCard(NSRect(origin: .zero, size: hosting.fittingSize), display: false)
    }
    panel.alphaValue = 0
    panel.isPutAway = true
    panel.orderFrontRegardless()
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
      context.timingFunction = .strong
      panel.animator().alphaValue = 0
    } completionHandler: {
      MainActor.assumeIsolated {
        guard self.openings == opening else {
          return
        }
        // Off the screen, so the keyboard goes where it would; then back, unseen, for the next opening.
        self.panel.orderOut(nil)
        let others = NSApplication.shared.windows.contains { $0 !== self.panel && $0.isVisible && $0.canBecomeMain }
        // Only while Echo still has the keyboard: if the person went elsewhere meanwhile, that's where they are.
        if !others, NSApplication.shared.isActive {
          self.previous?.activate()
        }
        self.previous = nil
        self.putAway()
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
      openSettings(nil)
    case .showMacs:
      close()
      openSettings(.macs)
    case .openSetup:
      close()
      openSetup()
    case .pairAgainSeen:
      echo.send(.pairAgainSeen)
    case .quit:
      NSApplication.shared.terminate(nil)
    case .close:
      close()
    }
  }

  private func draw(_ state: PanelState) {
    hosting.rootView = PanelView(state: state, opening: openings) { [weak self] in self?.handle($0) }
  }

  // The card's height follows its rows in step with them, its top kept under the glyph.
  private func fit(_ size: NSSize) {
    guard isOpen, size.height.isFinite, size.height > 0 else {
      return
    }
    panel.fitCard(size, over: Motion.panelChange)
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
}
