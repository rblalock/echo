import AppKit
import EchoUI
import SwiftUI

/// The Settings window: made once and shown again on request. While it is open, its permissions follow macOS.
final class SettingsController: NSObject, NSWindowDelegate {
  private let window: NSWindow
  private let hosting: NSHostingView<SettingsView>
  private let handler: SettingsHandler
  private var watching = false
  private var following: Following?
  private var activation: (any NSObjectProtocol)?
  // Where the window's place is kept between launches: a fixed name, not the title, which a language changes.
  private static let placeName = "Settings"

  init(handler: SettingsHandler) {
    self.handler = handler
    hosting = NSHostingView(rootView: SettingsView(state: Self.state(handler)) { _ in })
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
    window.delegate = self
    // Centred the first time; after that it opens where the person left it, this launch and the next.
    window.center()
    window.setFrameAutosaveName(Self.placeName)
  }

  /// Brings the window to the front.
  func show() {
    handler.echo.lookForMacs()
    if !watching {
      watching = true
      following = follow { [handler] in
        Self.state(handler)
      } apply: { [weak self] state in
        guard let self else {
          return
        }
        self.hosting.rootView = SettingsView(state: state) { [handler = self.handler] in handler.handle($0) }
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
    }
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  func windowWillClose(_ notification: Notification) {
    watching = false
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
      permissions: handler.permissions.states,
      openAtLogin: handler.loginItem.isOn,
      openAtLoginFailed: handler.loginItem.failed,
      problem: handler.echo.failure,
      reopening: handler.echo.reopening,
      version: (handler.configuration.version, handler.configuration.build)
    )
  }
}
