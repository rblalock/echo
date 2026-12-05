import AppKit
import EchoUI
import SwiftUI

/// The Settings window: made once and shown again on request. While it is open, its permissions follow macOS.
final class SettingsController: NSObject, NSWindowDelegate {
  private let window: NSWindow
  private let hosting: NSHostingView<SettingsView>
  private let handler: SettingsHandler
  private var following: Following?
  private var activation: (any NSObjectProtocol)?
  // The pane last asked for, and how many times one was, so the window turns to it even when it is asked for again.
  private var asked: SettingsPane?
  private var turn = 0
  // Where the window's place is kept between launches: a fixed name, not the title, which a language changes.
  private static let placeName = "Settings"

  init(handler: SettingsHandler) {
    self.handler = handler
    hosting = NSHostingView(rootView: SettingsView(state: Self.state(handler), pane: nil, turn: 0) { _ in })
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: SettingsLayout.width, height: SettingsLayout.height),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered,
      defer: true
    )
    super.init()
    // The chosen pane's title shows in the title bar, beside the sidebar, as in System Settings.
    hosting.sceneBridgingOptions = [.title, .toolbars]
    window.toolbarStyle = .unified
    window.title = SettingsWords.title
    window.contentView = hosting
    window.isReleasedWhenClosed = false
    // Over a visit in full screen on the Space the person is on, rather than taking them back to the desktop's.
    window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
    window.delegate = self
    // Centred the first time; after that it opens where the person left it, this launch and the next.
    window.center()
    window.setFrameAutosaveName(Self.placeName)
  }

  /// Brings the window to the front.
  ///
  /// - Parameter pane: The pane to turn to; nil keeps the one the person left it on.
  func show(pane: SettingsPane? = nil) {
    handler.echo.lookForMacs()
    asked = pane
    if pane != nil {
      turn += 1
    }
    if following == nil {
      following = follow { [handler] in
        Self.state(handler)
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
    } else {
      draw(Self.state(handler))
    }
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func draw(_ state: SettingsState) {
    hosting.rootView = SettingsView(state: state, pane: asked, turn: turn) { [handler] in
      handler.handle($0, from: .settings)
    }
  }

  // Another window taking the keys stops a recording, so a shortcut typed there is that window's.
  func windowDidResignKey(_ notification: Notification) {
    handler.shortcut.stop()
  }

  func windowWillClose(_ notification: Notification) {
    following?.stop()
    following = nil
    if let activation {
      NotificationCenter.default.removeObserver(activation)
    }
    activation = nil
    handler.permissions.end()
  }

  private static func state(_ handler: SettingsHandler) -> SettingsState {
    SettingsPresenter.state(
      sharing: handler.echo.sharing,
      name: handler.echo.name,
      macs: handler.echo.macs,
      others: handler.echo.otherMacs,
      preferences: handler.preferences.values,
      recording: handler.shortcut.isRecording,
      typed: handler.shortcut.last,
      permissions: handler.permissions.states,
      openAtLogin: handler.loginItem.isOn,
      openAtLoginFailed: handler.loginItem.failed,
      problem: handler.echo.problem,
      reopening: handler.echo.reopening,
      version: (handler.configuration.version, handler.configuration.build),
      macOS: handler.configuration.macOS
    )
  }
}
