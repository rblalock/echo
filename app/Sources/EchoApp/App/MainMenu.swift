import AppKit
import EchoUI

/// The menus a regular app shows while a viewer window is open: About, Settings, Hide and Quit, Edit, the viewer's
/// control, stats, scale and full screen, and Window. Each View item says whether it applies and is on as its menu
/// opens. While controlling, the picture takes every shortcut but ⌘Esc before the menus see it.
enum MainMenu {
  static func make(
    settings: @escaping () -> Void,
    viewer: @escaping () -> ViewerMenuState?,
    control: @escaping () -> Void,
    stats: @escaping () -> Void,
    scale: @escaping (ViewerScale) -> Void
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
        app.addItem(.separator())
        app.addItem(MenuAction.item(MenuWords.settings, key: String(MenuKeys.settings), action: settings))
        app.addItem(.separator())
        app.addItem(
          NSMenuItem(title: MainMenuWords.hide, action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        )
        let others = NSMenuItem(
          title: MainMenuWords.hideOthers,
          action: #selector(NSApplication.hideOtherApplications(_:)),
          keyEquivalent: "h"
        )
        others.keyEquivalentModifierMask = [.command, .option]
        app.addItem(others)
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
            keyEquivalent: String(MenuKeys.quit)
          )
        )
      }
    )
    menu.addItem(
      submenu(MainMenuWords.edit) { edit in
        edit.addItem(NSMenuItem(title: MainMenuWords.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: MainMenuWords.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(
          NSMenuItem(title: MainMenuWords.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        )
      }
    )
    menu.addItem(
      submenu(MainMenuWords.view) { view in
        view.addItem(
          MenuAction.item(
            MainMenuWords.takeControl,
            key: "\u{1b}",
            look: {
              let now = viewer()
              let title = now?.controlling == true ? MainMenuWords.giveBack : MainMenuWords.takeControl
              return MenuAction.Look(enabled: now?.canControl == true, title: title)
            },
            action: control
          )
        )
        view.addItem(
          MenuAction.item(
            MainMenuWords.stats,
            key: "i",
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
            key: "0",
            look: {
              let now = viewer()
              return MenuAction.Look(enabled: now?.connected == true, on: now?.scale == .fit)
            }
          ) { scale(.fit) }
        )
        view.addItem(
          MenuAction.item(
            MainMenuWords.actualSize,
            key: "1",
            look: {
              let now = viewer()
              return MenuAction.Look(enabled: now?.connected == true, on: now?.scale == .actual)
            }
          ) { scale(.actual) }
        )
        // AppKit's own item: it says Enter or Exit, and AppKit adds no second one beside it.
        let fullScreen = NSMenuItem(
          title: MainMenuWords.enterFullScreen,
          action: #selector(NSWindow.toggleFullScreen(_:)),
          keyEquivalent: "f"
        )
        fullScreen.keyEquivalentModifierMask = [.command, .control]
        view.addItem(fullScreen)
      }
    )
    let window = submenu(MainMenuWords.window) { window in
      window.addItem(
        NSMenuItem(
          title: MainMenuWords.minimize,
          action: #selector(NSWindow.performMiniaturize(_:)),
          keyEquivalent: "m"
        )
      )
      window.addItem(
        NSMenuItem(title: MainMenuWords.zoom, action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
      )
      window.addItem(
        NSMenuItem(title: MainMenuWords.close, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
      )
      window.addItem(.separator())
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
