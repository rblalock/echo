import AppKit
import EchoUI
import SwiftUI

/// The Settings window, in the main window's style: the sidebar and the card in one hosting view under a title band an
/// empty unified toolbar makes, so the window buttons sit level with the sidebar's toggle and the title band's words.
/// Made once and shown again on request. While it is open, its permissions follow macOS.
final class SettingsController: NSObject, NSWindowDelegate {
  private let window: NSWindow
  private let hosting: NSHostingView<SettingsView>
  private let handler: SettingsHandler
  // Only for its title band, which places the window buttons as the main window's.
  private let bar = NSToolbar()
  private var following: Following?
  private var activation: (any NSObjectProtocol)?
  private var keys: Any?
  private var session = SettingsSession()
  // Where the window's place is kept between launches: a fixed name, not the title, which a language changes.
  private static let placeName = "Settings"

  init(handler: SettingsHandler) {
    self.handler = handler
    hosting = NSHostingView(rootView: SettingsView(state: Self.state(handler, session: SettingsSession())) { _ in })
    window = NSWindow(
      contentRect: NSRect(origin: .zero, size: SettingsLayout.size),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered,
      defer: true
    )
    super.init()
    // The title is for the Window menu and the app switcher; the title band says "Settings / Section".
    window.title = SettingsWords.title
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.titlebarSeparatorStyle = .none
    window.toolbar = bar
    window.toolbarStyle = .unified
    // The window keeps its size; the content fills it.
    hosting.sizingOptions = []
    window.contentView = hosting
    window.isReleasedWhenClosed = false
    // Over a visit in full screen on the Space the person is on, rather than taking them back to the desktop's.
    window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
    window.delegate = self
    // Centred the first time; after that it opens where the person left it, this launch and the next.
    window.center()
    window.setFrameAutosaveName(Self.placeName)
    // A place kept by an earlier Settings of another size keeps only its origin.
    window.setContentSize(SettingsLayout.size)
  }

  /// Brings the window to the front.
  ///
  /// - Parameter section: The section to turn to; nil keeps the one the person left it on.
  func show(section: SettingsSection? = nil) {
    handler.echo.lookForMacs()
    if let section {
      turn(to: section)
    }
    if following == nil {
      following = follow { [weak self, handler] in
        Self.state(handler, session: self?.session ?? SettingsSession())
      } apply: { [weak self] in
        self?.draw($0)
      }
      handler.permissions.begin()
      handler.loginItem.refresh()
      // Open at Login may change in System Settings meanwhile: read again whenever Echo comes back.
      activation = NotificationCenter.default.addObserver(
        forName: NSApplication.didBecomeActiveNotification,
        object: nil,
        queue: .main
      ) { [loginItem = handler.loginItem] _ in
        MainActor.assumeIsolated { loginItem.refresh() }
      }
      keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
        self?.answer(event) == true ? nil : event
      }
    } else {
      redraw()
    }
    if !window.isVisible {
      // Laid out and drawn before it shows, with the buttons where they stand, so it never comes on screen half drawn.
      measureButtons()
      window.contentView?.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
    }
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
    // On screen, AppKit has placed the buttons for good.
    measureButtons()
  }

  /// Whether the sidebar shows, which the View menu's item says while Settings is key; nil while it isn't.
  var sidebarShown: Bool? {
    window.isKeyWindow ? session.sidebar == .shown : nil
  }

  /// Hides the sidebar, or shows it, from the toggle, the View menu or ⌃⌘S.
  func toggleSidebar() {
    session.sidebar = session.sidebar == .hidden ? .shown : .hidden
    redraw()
  }

  private func draw(_ state: SettingsState) {
    hosting.rootView = SettingsView(state: state) { [weak self] in
      self?.send($0)
    }
  }

  private func redraw() {
    draw(Self.state(handler, session: session))
  }

  // Leaving a section ends what was under way in it: a name being changed is kept as it shows, as a click away from
  // the editor does, and a shortcut being recorded is let go.
  private func turn(to section: SettingsSection) {
    guard section != session.section else {
      return
    }
    keepLook()
    handler.shortcut.stop()
    session.section = section
  }

  // Keeps the name being changed as it shows, if one is.
  private func keepLook() {
    if let keeping = MacEdit.answer(.save, to: &session.editing) {
      handler.echo.send(keeping)
    }
  }

  // The section, the sidebar and this Mac's name and icon are this window's own; the rest is the handler's.
  private func send(_ event: SettingsEvent) {
    switch event {
    case .choose(let section):
      turn(to: section)
      redraw()
    case .toggleSidebar:
      toggleSidebar()
    case .editThisMac:
      let echo = handler.echo
      keepLook()
      session.editing = MacEdit(.thisMac, place: .onRow, own: echo.ownName, look: echo.looks.thisMac)
      redraw()
    case .editor(let change):
      if let keeping = MacEdit.answer(change, to: &session.editing) {
        handler.echo.send(keeping)
      }
      redraw()
    default:
      handler.handle(event, from: .settings)
    }
  }

  // Where the window buttons end (``NSWindow/buttonsEnd``), which the toggle and the title band's words keep clear of.
  private func measureButtons() {
    guard let buttons = window.buttonsEnd, buttons != session.windowButtons else {
      return
    }
    session.windowButtons = buttons
    redraw()
  }

  // ↑ and ↓ turn the sections while the window has the keys and no field takes them (``SettingsKeys``).
  private func answer(_ event: NSEvent) -> Bool {
    guard event.window === window, !(window.firstResponder is NSText) else {
      return false
    }
    let held = event.modifierFlags.intersection([.command, .control, .option, .shift])
    guard
      let section = SettingsKeys.section(
        keyCode: event.keyCode,
        hasModifiers: !held.isEmpty,
        recording: handler.shortcut.isRecording,
        from: session.section
      )
    else {
      return false
    }
    turn(to: section)
    redraw()
    return true
  }

  // Another window taking the keys stops a recording, so a shortcut typed there is that window's.
  func windowDidResignKey(_ notification: Notification) {
    handler.shortcut.stop()
  }

  func windowWillClose(_ notification: Notification) {
    keepLook()
    following?.stop()
    following = nil
    if let activation {
      NotificationCenter.default.removeObserver(activation)
    }
    activation = nil
    if let keys {
      NSEvent.removeMonitor(keys)
    }
    keys = nil
    handler.permissions.end()
  }

  private static func state(_ handler: SettingsHandler, session: SettingsSession) -> SettingsState {
    let echo = handler.echo
    return SettingsPresenter.state(
      session: session,
      sharing: echo.sharing,
      name: echo.ownName,
      macs: echo.macs,
      others: echo.otherMacs,
      looks: session.editing?.shown(over: echo.looks) ?? echo.looks,
      preferences: handler.preferences.values,
      recording: handler.shortcut.isRecording,
      typed: handler.shortcut.last,
      permissions: handler.permissions.states,
      openAtLogin: handler.loginItem.isOn,
      openAtLoginFailed: handler.loginItem.failed,
      openAtLoginWaits: handler.loginItem.waits,
      problem: echo.problem,
      reopening: echo.reopening,
      version: (handler.configuration.version, handler.configuration.build),
      updates: handler.configuration.updateSource != nil,
      macOS: handler.configuration.macOS
    )
  }
}
