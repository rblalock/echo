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
  private var note: GuardNoteController?
  private var posted: PostedInputGuard?
  private var handler: SettingsHandler?
  private var guide: GuideController?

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
    let guide = GuideController(
      echo: container.echo,
      permissions: container.permissions,
      preferences: container.preferences,
      configuration: container.configuration
    ) { [weak self] in
      self?.handler?.reopen()
    } bringBack: { [weak self] in
      self?.show($0)
    }
    self.guide = guide
    let handler = SettingsHandler(
      echo: container.echo,
      preferences: container.preferences,
      permissions: container.permissions,
      loginItem: LoginItemState(.live),
      configuration: container.configuration,
      guide: guide
    )
    self.handler = handler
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
    banner = BannerController(handler: handler)
    let note = GuardNoteController(name: container.echo.name)
    self.note = note
    let posted = PostedInputGuard(opening: container.echo.opening) { note.show(at: $0) }
    self.posted = posted
    // On while sharing, and until a service switched off has withdrawn its sessions' input, so no tagged event slips
    // into Echo's windows as a session starts or ends; set again as each session starts, which makes a tap missing
    // before.
    follow { [echo = container.echo] in
      (echo.guarding, echo.host.viewer != nil)
    } apply: { guarding, _ in
      posted.set(guarding)
    }
    menuBar = MenuBarController(echo: container.echo) {
      settings.show(pane: $0)
    } openSetup: {
      setup.show()
    }
    resumeGuide(container.preferences)
  }

  // A guide cut short by Quit & Reopen picks up where the person was, with the window it came from; an older mark
  // is dropped, and the rows say what's left.
  private func resumeGuide(_ preferences: Preferences) {
    guard let mark = preferences.guideMark else {
      return
    }
    guard mark.resumes(now: .now) else {
      preferences.guideMark = nil
      return
    }
    show(mark.origin)
    guide?.resume(mark)
  }

  // Brings back the window the permission guide was opened from: Setup, even when finished, or Settings on Sharing.
  private func show(_ origin: GuideMark.Origin) {
    switch origin {
    case .setup: setup?.show()
    case .settings: settings?.show(pane: .sharing)
    }
  }
}
