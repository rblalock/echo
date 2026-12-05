import AppKit
import Testing

@testable import EchoApp

@MainActor
struct ScreenEdgesTests {
  private let proposed: NSApplication.PresentationOptions = [.fullScreen, .autoHideMenuBar, .autoHideDock]
  // `.disableScreenCornerInteractions`, macOS 27's, named by its value so the rule is checked on macOS 26 too: a flag
  // that, once set, outlives the set that set it.
  private let screenCorners = NSApplication.PresentationOptions(rawValue: 1 << 15)

  @Test("watching keeps what macOS proposed and lets the title bar hide with the menu bar")
  func watching() {
    #expect(ScreenEdges.options(proposed: proposed, controlling: false) == proposed.union(.autoHideToolbar))
  }

  @Test("controlling hides the menu bar and the Dock together, never one without the other")
  func controlling() {
    for proposal in [proposed, [.fullScreen, .hideDock, .autoHideMenuBar]] {
      let options = ScreenEdges.options(proposed: proposal, controlling: true)
      #expect(options.isSuperset(of: [.hideMenuBar, .hideDock]))
      #expect(options.isDisjoint(with: [.autoHideMenuBar, .autoHideDock]))
    }
  }

  @Test("other options macOS proposed pass through untouched")
  func passesThrough() {
    let other: NSApplication.PresentationOptions = [.disableProcessSwitching, .disableHideApplication]
    for controlling in [false, true] {
      let options = ScreenEdges.options(proposed: proposed.union(other), controlling: controlling)
      #expect(options.isSuperset(of: other))
    }
  }

  @Test("full screen is never dropped from the options, and the screen corners are never touched")
  func alwaysFullScreen() {
    for controlling in [false, true] {
      let options = ScreenEdges.options(proposed: [], controlling: controlling)
      #expect(options.contains(.fullScreen))
      #expect(options.isDisjoint(with: screenCorners))
    }
  }

  @Test("giving control back gives exactly the watching options back")
  func givenBack() {
    let controlling = ScreenEdges.options(proposed: proposed, controlling: true)
    let back = ScreenEdges.change(from: controlling, proposed: proposed, controlling: false)
    #expect(back == ScreenEdges.options(proposed: proposed, controlling: false))
  }

  @Test("options already in force are not assigned again")
  func inForce() {
    let watching = ScreenEdges.options(proposed: proposed, controlling: false)
    #expect(ScreenEdges.change(from: watching, proposed: proposed, controlling: false) == nil)
    let controlling = ScreenEdges.options(proposed: proposed, controlling: true)
    #expect(ScreenEdges.change(from: controlling, proposed: proposed, controlling: true) == nil)
  }
}
