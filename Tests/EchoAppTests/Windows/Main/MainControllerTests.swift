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
    return MainController(
      echo: echo,
      preferences: preferences,
      permissions: PermissionWatch(),
      pane: pane,
      checkUpdates: {},
      openSettings: { _ in },
      openSetup: {},
      toggleFullScreen: {}
    )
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

  @Test("a name typed shows at once; Esc puts it back, Save keeps it, and nothing after either counts")
  func editingThisMac() throws {
    let suite = "echo-tests-editing"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = Preferences(defaults)
    let main = controller(preferences)
    main.send(.edit(.thisMac, .onRow))
    main.send(.editor(.name("Desk")))
    #expect(main.state.sidebar.thisMac.name == "Desk")
    main.send(.editor(.cancel))
    main.send(.editor(.save))
    #expect(preferences.looks.thisMac == MacLook())
    #expect(main.state.sidebar.editor == nil)
    main.send(.edit(.thisMac, .inPlace))
    main.send(.editor(.name("Desk")))
    main.send(.editor(.save))
    main.send(.editor(.cancel))
    #expect(preferences.looks.thisMac == MacLook(name: "Desk"))
  }

  @Test("anything else done in the window keeps the name being changed, and none is changed in place under a question")
  func editingEnds() throws {
    let suite = "echo-tests-editing-ends"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = Preferences(defaults)
    let main = controller(preferences)
    main.send(.edit(.thisMac, .onRow))
    main.send(.editor(.name("Desk")))
    main.send(.stay)
    #expect(preferences.looks.thisMac == MacLook(name: "Desk"))
    main.session.switching = SwitchAsk(choiceID: "Studio", visit: 1)
    main.send(.edit(.thisMac, .inPlace))
    #expect(main.session.editing == nil)
  }
}
