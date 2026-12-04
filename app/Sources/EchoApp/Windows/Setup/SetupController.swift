import AppKit
import EchoLink
import EchoUI
import SwiftUI

/// Setup: opens at launch until the person is done, then Echo lives in the menu bar.
final class SetupController: NSObject, NSWindowDelegate {
  private let window: NSWindow
  private let hosting: FittingHostingView<SetupView>
  private let handler: SettingsHandler
  private var following: Following?

  init(handler: SettingsHandler) {
    self.handler = handler
    hosting = FittingHostingView(rootView: SetupView(state: Self.state(handler), send: { _ in }, choose: { _ in }))
    hosting.sizingOptions = [.intrinsicContentSize]
    window = NSWindow(
      contentRect: .zero,
      styleMask: [.titled, .closable, .fullSizeContentView],
      backing: .buffered,
      defer: true
    )
    super.init()
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.title = SetupWords.title
    window.contentView = hosting.pinnedToTop()
    window.isReleasedWhenClosed = false
    window.delegate = self
    hosting.resized = { [weak self] in
      self?.fit($0)
    }
  }

  /// Shows Setup when the person hasn't finished it.
  func showIfNeeded() {
    guard !handler.preferences.setupDone else {
      return
    }
    show()
  }

  /// Shows Setup, or brings it to the front.
  func show() {
    guard following == nil else {
      NSApplication.shared.activate()
      window.makeKeyAndOrderFront(nil)
      return
    }
    handler.permissions.begin()
    handler.echo.lookForMacs()
    following = follow { [handler] in
      Self.state(handler)
    } apply: { [weak self] in
      self?.draw($0)
    }
    window.setContentSize(hosting.fittingSize)
    window.center()
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func draw(_ state: SetupState) {
    hosting.rootView = SetupView(
      state: state,
      send: { [handler] in handler.handle($0, from: .setup) },
      choose: { [weak self] in self?.choose($0) }
    )
  }

  // A row coming or going, such as Screen Recording with Share this Mac, resizes the window as the system does,
  // keeping its top edge, in step with the rows.
  private func fit(_ size: NSSize) {
    guard window.isVisible else {
      return
    }
    window.fit(size, over: Motion.crossFade)
  }

  // Whether Tailscale is installed is read, not followed, and the person may have installed it or signed in to it
  // meanwhile: Setup looks again and reads it afresh each time it comes back to the front. Nothing polls.
  func windowDidBecomeKey(_ notification: Notification) {
    guard following != nil else {
      return
    }
    handler.echo.lookForMacs()
    draw(Self.state(handler))
  }

  func windowWillClose(_ notification: Notification) {
    handler.permissions.end()
    following?.stop()
    following = nil
  }

  private func choose(_ choice: SetupChoice) {
    if choice == .done {
      handler.preferences.setupDone = true
    }
    window.close()
  }

  private static func state(_ handler: SettingsHandler) -> SetupState {
    SetupPresenter.state(
      sharing: handler.echo.sharing,
      onTailnet: handler.echo.directory.onTailnet,
      onNetwork: handler.echo.directory.onNetwork,
      tailscaleInstalled: handler.configuration.hasTailscale,
      preferences: handler.preferences.values,
      permissions: handler.permissions.states,
      problem: handler.echo.problem,
      reopening: handler.echo.reopening,
      macOS: handler.configuration.macOS
    )
  }
}
