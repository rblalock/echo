import AppKit
import EchoLink
import EchoUI
import SwiftUI

/// Setup: opens at launch until the person is done, then Echo lives in the menu bar.
final class SetupController: NSObject, NSWindowDelegate {
  private let window: NSWindow
  private let hosting: NSHostingView<SetupView>
  private let handler: SettingsHandler
  private var following: Following?

  init(handler: SettingsHandler) {
    self.handler = handler
    hosting = NSHostingView(rootView: SetupView(state: Self.state(handler), send: { _ in }, choose: { _ in }))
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
    window.contentView = hosting
    window.isReleasedWhenClosed = false
    window.delegate = self
  }

  /// Shows Setup when the person hasn't finished it.
  func showIfNeeded() {
    guard !handler.preferences.setupDone, !window.isVisible else {
      return
    }
    handler.permissions.begin()
    handler.echo.lookForMacs()
    following = follow { [handler] in
      Self.state(handler)
    } apply: { [weak self] state in
      guard let self else {
        return
      }
      self.hosting.rootView = SetupView(
        state: state,
        send: { [handler = self.handler] in handler.handle($0) },
        choose: { [weak self] in self?.choose($0) }
      )
      self.fitHeight()
    }
    window.setContentSize(hosting.fittingSize)
    window.center()
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  // A row coming or going, such as Screen Recording with Share this Mac, resizes the window as the system does,
  // keeping its top edge.
  private func fitHeight() {
    let height = hosting.fittingSize.height
    guard window.isVisible, Rounding.differs(window.contentLayoutRect.height, height) else {
      return
    }
    var frame = window.frame
    let content = window.frameRect(forContentRect: NSRect(origin: .zero, size: hosting.fittingSize))
    frame.origin.y += frame.height - content.height
    frame.size.height = content.height
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.windowFit
      context.timingFunction = .strong
      let animator = window.animator()
      animator.setFrame(frame, display: true)
    }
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
      reopening: handler.echo.reopening
    )
  }
}
