import AppKit

/// Makes the app's parts once, at launch, and keeps them.
final class AppDelegate: NSObject, NSApplicationDelegate {
  /// The longest quitting waits for both sides to end properly; reopening waits as long.
  static let quitLimit = Duration.seconds(2)

  private var container: AppContainer?
  private var menuBar: MenuBarController?
  private var settings: SettingsController?
  private var approval: ApprovalController?
  private var banner: BannerController?
  private var setup: SetupController?
  private let posted = PostedInputGuard()

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let echo = container?.echo else {
      return .terminateNow
    }
    // Quitting waits for both sides to end properly, never longer than the limit.
    firstOf(
      { await echo.prepareToQuit() },
      orAfter: Self.quitLimit,
      then: { sender.reply(toApplicationShouldTerminate: true) }
    )
    return .terminateLater
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let container = AppContainer()
    self.container = container
    let handler = SettingsHandler(
      echo: container.echo,
      preferences: container.preferences,
      permissions: container.permissions,
      loginItem: LoginItemState(.live),
      configuration: container.configuration
    )
    let settings = SettingsController(handler: handler)
    self.settings = settings
    NSApplication.shared.mainMenu = MainMenu.make(
      settings: { settings.show() },
      viewer: { container.echo.viewer?.menu },
      control: { container.echo.viewer?.toggleControl() },
      stats: { container.echo.viewer?.toggleStats() },
      scale: { container.echo.viewer?.show(scale: $0) }
    )
    let setup = SetupController(handler: handler)
    self.setup = setup
    setup.showIfNeeded()
    approval = ApprovalController(echo: container.echo)
    banner = BannerController(echo: container.echo)
    // On while sharing, and until a service switched off has withdrawn its sessions' input, so no tagged event slips
    // into Echo's windows as a session starts or ends; set again as each session starts, which makes a tap missing
    // before.
    follow { [echo = container.echo] in
      (echo.guarding, echo.host.viewer != nil)
    } apply: { [posted = self.posted] guarding, _ in
      posted.set(guarding)
    }
    menuBar = MenuBarController(echo: container.echo) { settings.show() }
  }
}
