import AppKit
import EchoUI

/// The menus a regular app shows while the main window is open: About, Settings, Hide and Quit, Edit, a visit's
/// control, stats and scale, the sidebar and full screen, and Window with the main window in it. Each View item says
/// whether it applies and is on as its menu opens. While controlling, the picture takes every shortcut but the control
/// shortcut before the menus see it, ⌃⌘S too.
enum MainMenu {
  static func make(
    settings: @escaping () -> Void,
    checkUpdates: @escaping () -> Void,
    viewer: @escaping () -> ViewerMenuState?,
    controlShortcut: @escaping @MainActor () -> ControlShortcut,
    control: @escaping () -> Void,
    stats: @escaping () -> Void,
    scale: @escaping (ViewerScale) -> Void,
    sidebarShown: @escaping () -> Bool?,
    toggleSidebar: @escaping () -> Void,
    showWindow: @escaping () -> Void
  ) -> NSMenu {
    let menu = NSMenu()
    menu.addItem(
      submenu(MenuWords.title) { app in
        app.addItem(
          NSMenuItem(
            title: MainMenuWords.about,
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
          )
        )
        app.addItem(MenuAction.item(MenuWords.checkUpdates, chord: nil, action: checkUpdates))
        app.addItem(.separator())
        app.addItem(MenuAction.item(MenuWords.settings, chord: MenuKeys.settings, action: settings))
        app.addItem(.separator())
        app.addItem(
          NSMenuItem(title: MainMenuWords.hide, action: #selector(NSApplication.hide(_:)), chord: MenuKeys.hide)
        )
        app.addItem(
          NSMenuItem(
            title: MainMenuWords.hideOthers,
            action: #selector(NSApplication.hideOtherApplications(_:)),
            chord: MenuKeys.hideOthers
          )
        )
        app.addItem(
          NSMenuItem(
            title: MainMenuWords.showAll,
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
          )
        )
        app.addItem(.separator())
        app.addItem(
          NSMenuItem(
            title: MenuWords.quit,
            action: #selector(NSApplication.terminate(_:)),
            chord: MenuKeys.quit
          )
        )
      }
    )
    menu.addItem(
      submenu(MainMenuWords.edit) { edit in
        edit.addItem(
          NSMenuItem(
            title: MainMenuWords.copy,
            action: #selector(NSText.copy(_:)),
            chord: MenuKeys.copy
          )
        )
        edit.addItem(
          NSMenuItem(
            title: MainMenuWords.paste,
            action: #selector(NSText.paste(_:)),
            chord: MenuKeys.paste
          )
        )
        edit.addItem(
          NSMenuItem(
            title: MainMenuWords.selectAll,
            action: #selector(NSText.selectAll(_:)),
            chord: MenuKeys.selectAll
          )
        )
      }
    )
    menu.addItem(
      submenu(MainMenuWords.view) { view in
        let controlItem = MenuAction.item(
          MainMenuWords.takeControl,
          chord: nil,
          look: {
            let now = viewer()
            let title = now?.controlling == true ? MainMenuWords.giveBack : MainMenuWords.takeControl
            return MenuAction.Look(enabled: now?.canControl == true, title: title)
          },
          action: control
        )
        // Its keys show the shortcut the person chose, changed as they choose another. The picture takes the shortcut
        // itself, by its key's place; the menu answers it only while no picture shows.
        follow(controlShortcut) { shortcut in
          controlItem.keyEquivalent = shortcut.character
          controlItem.keyEquivalentModifierMask = shortcut.modifiers.eventFlags
        }
        view.addItem(controlItem)
        view.addItem(
          MenuAction.item(
            MainMenuWords.stats,
            chord: MenuKeys.stats,
            look: {
              let now = viewer()
              let title = now?.showsStats == true ? MainMenuWords.hideStats : MainMenuWords.stats
              return MenuAction.Look(enabled: now?.connected == true, title: title)
            },
            action: stats
          )
        )
        view.addItem(.separator())
        view.addItem(
          MenuAction.item(
            MainMenuWords.fit,
            chord: MenuKeys.fit,
            look: {
              let now = viewer()
              return MenuAction.Look(enabled: now?.connected == true, on: now?.scale == .fit)
            }
          ) { scale(.fit) }
        )
        view.addItem(
          MenuAction.item(
            MainMenuWords.actualSize,
            chord: MenuKeys.actualSize,
            look: {
              let now = viewer()
              return MenuAction.Look(enabled: now?.connected == true, on: now?.scale == .actual)
            }
          ) { scale(.actual) }
        )
        view.addItem(.separator())
        // For the main window or Settings while it is key: Hide while the sidebar shows, beside the card or over it.
        view.addItem(
          MenuAction.item(
            MainWords.hideSidebar,
            chord: MenuKeys.sidebar,
            look: {
              let shown = sidebarShown()
              let title = shown == false ? MainWords.showSidebar : MainWords.hideSidebar
              return MenuAction.Look(enabled: shown != nil, title: title)
            },
            action: toggleSidebar
          )
        )
        // AppKit's own item: it says Enter or Exit, and AppKit adds no second one beside it.
        view.addItem(
          NSMenuItem(
            title: MainMenuWords.enterFullScreen,
            action: #selector(NSWindow.toggleFullScreen(_:)),
            chord: MenuKeys.fullScreen
          )
        )
      }
    )
    let window = submenu(MainMenuWords.window) { window in
      window.addItem(
        NSMenuItem(
          title: MainMenuWords.minimize,
          action: #selector(NSWindow.performMiniaturize(_:)),
          chord: MenuKeys.minimize
        )
      )
      window.addItem(
        NSMenuItem(title: MainMenuWords.zoom, action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
      )
      window.addItem(
        NSMenuItem(
          title: MainMenuWords.close,
          action: #selector(NSWindow.performClose(_:)),
          chord: MenuKeys.close
        )
      )
      window.addItem(.separator())
      window.addItem(MenuAction.item(MainWords.windowTitle, chord: nil, action: showWindow))
      window.addItem(
        NSMenuItem(
          title: MainMenuWords.bringAllToFront,
          action: #selector(NSApplication.arrangeInFront(_:)),
          keyEquivalent: ""
        )
      )
    }
    menu.addItem(window)
    NSApplication.shared.windowsMenu = window.submenu
    return menu
  }

  private static func submenu(_ title: String, fill: (NSMenu) -> Void) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let menu = NSMenu(title: title)
    fill(menu)
    item.submenu = menu
    return item
  }
}
