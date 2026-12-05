import EchoHost
import EchoLink
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct MainControllerTests {
  private func controller(_ preferences: Preferences) -> MainController {
    let nowhere = FileManager.default.temporaryDirectory.appending(path: "echo-tests-main-nowhere")
    let hidden = HiddenWindows()
    let pane = PicturePane(preferences: preferences, leftOut: hidden)
    let echo = EchoController(
      thisMac: .failure(.identityUnavailable),
      tailnet: Tailnet { [] },
      nearby: Nearby { [] },
      preferences: preferences,
      hidden: hidden,
      makeViewer: { thisMac, onChange in
        ViewerController(
          thisMac: thisMac,
          preferences: preferences,
          pane: pane,
          present: {},
          download: {},
          onChange: onChange
        )
      },
      arrivals: nowhere,
      kept: nowhere
    )
    return MainController(echo: echo, preferences: preferences, permissions: PermissionWatch(), pane: pane) { _ in
    } openSetup: {
    } toggleFullScreen: {
    }
  }

  @Test("the sidebar the person hid stays hidden in the next window, and showing it over the card changes nothing")
  func toggleRemembered() throws {
    let suite = "echo-tests-sidebar"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = controller(Preferences(defaults))
    first.toggleSidebar()
    #expect(controller(Preferences(defaults)).session.sidebar.hidden)
    let narrow = controller(Preferences(defaults))
    narrow.resized(to: CGSize(width: 600, height: 600))
    narrow.toggleSidebar()
    #expect(narrow.session.sidebar.overlay)
    #expect(Preferences(defaults).sidebarHidden)
  }
}
