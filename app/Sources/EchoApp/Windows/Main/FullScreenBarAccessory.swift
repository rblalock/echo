import AppKit
import EchoUI
import SwiftUI

/// The header in the title bar macOS slides down with the menu bar while a visit's picture takes the screen: one
/// accessory across the top of the title bar, which AppKit starts a gap after the window buttons, with no ground of its
/// own, as AppKit draws the title bar's ground round the buttons whatever the accessory draws.
final class FullScreenBarAccessory {
  private let controller = NSTitlebarAccessoryViewController()
  private let hosting: FullScreenBarHosting
  private unowned let window: NSWindow

  /// Creates the bar for `window`, not yet in its title bar.
  ///
  /// - Parameters:
  ///   - window: The main window, which owns the bar.
  ///   - state: What the window draws now.
  ///   - heightChanged: Called with the title bar's height in full screen as macOS lays it out.
  init(window: NSWindow, state: MainState, heightChanged: @escaping (CGFloat) -> Void) {
    self.window = window
    hosting = FullScreenBarHosting(rootView: FullScreenBar(state: state) { _ in })
    hosting.heightChanged = heightChanged
    hosting.sizingOptions = []
    controller.layoutAttribute = .top
    controller.view = hosting
  }

  /// Shows what the window draws in its title bar while a picture takes the screen, and takes the bar away as soon as
  /// none does, leaving full screen included. It is put on only once the window has landed, never on its way, so the
  /// layout a change sets off with is the one it lands with.
  ///
  /// - Parameters:
  ///   - state: What the window draws.
  ///   - landed: Whether the window is in full screen or out of it, not on its way.
  ///   - send: Receives what the person does.
  func show(_ state: MainState, landed: Bool, send: @escaping (MainEvent) -> Void) {
    if !state.layout.headerRidesInBar {
      controller.removeFromParent()
    } else if landed, controller.parent == nil {
      window.addTitlebarAccessoryViewController(controller)
    }
    if controller.parent != nil {
      hosting.rootView = FullScreenBar(state: state, send: send)
    }
  }
}
