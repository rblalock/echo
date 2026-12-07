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
  private var mainController: MainController?
  private var main: MainWindow?

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let container, !container.updates.handedOff else {
      return .terminateNow
    }
    let updating = container.updates.prepareToQuit()
    let echo = container.echo
    // Quitting waits for both sides to end properly, never longer than the limit; then for an update to eject its disk
    // image, or to give up installing and put the previous Echo back, which is quick, never longer than an install
    // may wait for the new version to open.
    firstOf(
      { await echo.prepareToQuit() },
      orAfter: Self.quitLimit,
      then: {
        firstOf(
          { await updating?.value },
          orAfter: HandoffLaunch.openLimit,
          then: { sender.reply(toApplicationShouldTerminate: true) }
        )
      }
    )
    return .terminateLater
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let configuration = Configuration.live()
    let handoff: UpdateHandshake?
    switch UpdateLaunch.register(configuration) {
    case .ordinary:
      handoff = nil
    case .handingOver(let handshake):
      handoff = handshake
    case .quit:
      NSApplication.shared.terminate(nil)
      return
    }
    guard UpdateLaunch.isUnfinished(configuration) else {
      start(configuration, handoff: handoff, recoveryFailure: nil)
      return
    }
    // Unstructured: an update cut short is finished or undone before startup, which waits for it; its signature checks
    // run as child processes, off the main thread.
    Task {
      switch await UpdateLaunch.recover(configuration) {
      case .start(let failure):
        start(configuration, handoff: handoff, recoveryFailure: failure)
      case .quit:
        NSApplication.shared.terminate(nil)
      }
    }
  }

  // Builds the app's parts and opens what the launch calls for; a copy that finished an update then says it is ready.
  private func start(_ configuration: Configuration, handoff: UpdateHandshake?, recoveryFailure: UpdateFailure?) {
    let checkUpdates: () -> Void = { [weak self] in self?.checkForUpdates() }
    let container = AppContainer(
      configuration: configuration,
      checkUpdates: checkUpdates,
      present: { [weak self] in self?.presentMain() }
    )
    self.container = container
    if let recoveryFailure { container.updates.recoveryFailed(recoveryFailure) }
    follow { [updates = container.updates] in
      updates.phase.mustShow
    } apply: { [weak self] mustShow in
      if mustShow { self?.presentMain() }
    }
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
      guide: guide,
      shortcut: ShortcutRecorder(preferences: container.preferences) { KeyCapture.macOSShortcuts() }
    )
    self.handler = handler
    let settings = SettingsController(handler: handler)
    self.settings = settings
    let setup = SetupController(handler: handler) { [weak self] in
      self?.presentMain()
    }
    self.setup = setup
    let controller = MainController(
      echo: container.echo,
      preferences: container.preferences,
      permissions: container.permissions,
      pane: container.pane,
      checkUpdates: checkUpdates
    ) {
      settings.show(section: $0)
    } openSetup: {
      setup.show()
    } toggleFullScreen: { [weak self] in
      self?.main?.toggleFullScreen(nil)
    }
    mainController = controller
    NSApplication.shared.mainMenu = MainMenu.make(
      settings: { settings.show() },
      checkUpdates: checkUpdates,
      viewer: { container.echo.viewer?.menu },
      controlShortcut: { container.preferences.controlShortcut },
      control: { container.echo.viewer?.toggleControl() },
      stats: { container.echo.viewer?.toggleStats() },
      scale: { container.echo.viewer?.show(scale: $0) },
      // For Settings or the main window, whichever is key.
      sidebarShown: { [weak self] in
        settings.sidebarShown ?? (self?.main?.isKeyWindow == true ? controller.sidebarShown : nil)
      },
      toggleSidebar: {
        if settings.sidebarShown != nil {
          settings.toggleSidebar()
        } else {
          controller.toggleSidebar()
        }
      },
      showWindow: { [weak self] in self?.presentMain() }
    )
    #if DEBUG
      NSApplication.shared.mainMenu?.addItem(DebugMenu.make { container.echo.viewer?.holdLink(for: $0) })
    #endif
    approval = ApprovalController(echo: container.echo)
    banner = BannerController(handler: handler)
    let note = GuardNoteController { [echo = container.echo] in echo.name }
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
    menuBar = MenuBarController(echo: container.echo, checkUpdates: checkUpdates) {
      controller.open($0)
    } openSettings: {
      settings.show(section: $0)
    } openSetup: {
      setup.show()
    }
    open(container.preferences)
    if let handoff, !UpdateLaunch.confirm(handoff) {
      NSApplication.shared.terminate(nil)
      return
    }
    // Unstructured: tidying what earlier updates left runs to its end on its own, off the main thread, after startup.
    Task {
      await UpdateLaunch.tidy(configuration)
    }
  }

  // Opening Echo again while it runs, from Spotlight, Finder or the Dock, brings the main window forward, or Setup
  // while it isn't done. Echo answers it itself: the panel put away is always on screen, unseen.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    guard let container else {
      return false
    }
    if container.preferences.setupDone {
      presentMain()
    } else {
      setup?.show()
    }
    return false
  }

  // Check for Updates: in the main window's card; a build that names no update feed opens the page Echo is downloaded
  // from instead.
  private func checkForUpdates() {
    guard let container else {
      return
    }
    guard container.configuration.updateSource != nil else {
      if let releases = container.configuration.releases {
        NSWorkspace.shared.open(releases)
      }
      return
    }
    presentMain()
    container.updates.check()
  }

  // The main window is made the first time it is wanted, not at every launch.
  private func presentMain() {
    guard let mainController, let container else {
      return
    }
    let window = main ?? MainWindow(controller: mainController, pane: container.pane, updates: container.updates)
    main = window
    window.present()
    // Not as a visit brings the window forward: a card nobody asked for would sit over the other Mac's picture.
    if container.echo.viewer?.visiting == nil {
      container.updates.checkWhenOpened()
    }
  }

  // What opens as Echo starts: a guide cut short by Quit & Reopen picks up where the person was, with the window it
  // came from, an older mark being dropped; else Setup until it is done; else the main window, unless macOS opened
  // Echo at login, when only the menu bar item shows.
  private func open(_ preferences: Preferences) {
    let mark = preferences.guideMark
    let resumes = mark?.resumes(now: .now) == true
    if mark != nil, !resumes {
      preferences.guideMark = nil
    }
    let launch = Launch.opening(atLogin: LoginLaunch.now, setupDone: preferences.setupDone, resumesGuide: resumes)
    switch launch {
    case .guide:
      if let mark {
        show(mark.origin)
        guide?.resume(mark)
      }
    case .setup:
      setup?.show()
    case .window:
      presentMain()
    case .menuBarOnly:
      break
    }
  }

  // Brings back the window the permission guide was opened from: Setup, even when finished, or Settings on Sharing.
  private func show(_ origin: GuideMark.Origin) {
    switch origin {
    case .setup: setup?.show()
    case .settings: settings?.show(section: .sharing)
    }
  }
}
