#if DEBUG
  /// States for previews, in the words the app uses.
  enum PreviewStates {
    static let controlling = ViewerChromeState(
      name: "Studio",
      status: "Controlling",
      dot: .acting,
      hasPicture: true,
      mode: .controlling,
      canControl: true,
      watch: "Watch",
      control: "Control",
      stats: "Stats",
      fit: "Fit",
      actual: "100%",
      scale: .fit,
      modeLabel: "Watch or control",
      watchHelp: "Watch  ⌘Esc",
      controlHelp: "Control  ⌘Esc",
      scaleLabel: "Picture size",
      fullScreen: "Full Screen",
      fullScreenSymbol: "arrow.up.left.and.arrow.down.right",
      displays: ["Built-in Retina Display", "Studio Display"],
      shownDisplayName: "Built-in Retina Display",
      showsStats: true,
      trailing: "Disconnect",
      message: nil,
      reconnecting: nil,
      reconnectingDetail: nil,
      note: nil,
      controlNote: ControlNote(lead: "Your keys and clicks go to Studio", keys: "⌘ Esc", tail: "gives back"),
      statsLines: [
        StatsLine(label: "Delay", value: "18ms · 31ms"),
        StatsLine(label: "Frames", value: "60 fps"),
        StatsLine(label: "Picture", value: "2880 × 1800"),
        StatsLine(label: "Data", value: "6.2 MB/s"),
        StatsLine(label: "Round trip", value: "4ms"),
        StatsLine(label: "Encode", value: "6ms"),
        StatsLine(label: "Network", value: "5ms"),
        StatsLine(label: "Decode", value: "2ms"),
        StatsLine(label: "Draw", value: "8ms"),
        StatsLine(label: "Quality", value: "Sharp · 22"),
        StatsLine(label: "Late", value: "0 in 5 s"),
      ]
    )

    static let ended = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "stop.fill", tone: .ended),
      title: "Studio ended the session",
      body: "It was stopped on Studio. You can open it again while it's shared.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Open Again", event: .again, isDefault: true),
      escape: .close
    )

    static let cantReach = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "wifi.slash", tone: .ended),
      title: "Can't reach Studio",
      body: "Make sure Studio is awake, with Echo open and Share this Mac on.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Try Again", event: .again, isDefault: true),
      escape: .close
    )

    static let lost = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "wifi.slash", tone: .ended),
      title: "Lost the connection to Studio",
      body: "Echo tried for 2 minutes. Make sure Studio is awake and online.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Try Again", event: .again, isDefault: true),
      escape: .close
    )

    static let notAllowed = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "hand.raised.fill", tone: .ended),
      title: "Studio didn't allow this Mac",
      body: "Nobody allowed it there in time. Ask again when someone is at Studio.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Ask Again", event: .again, isDefault: true),
      escape: .close
    )

    static let lostPairing = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "link.badge.plus", tone: .ended),
      title: "Studio needs to pair again",
      body: "This Mac lost its pairing. On Studio, forget MacBook Pro, then try again.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Try Again", event: .again, isDefault: true),
      help: "On Studio:",
      helpPath: "Echo Settings › Macs › MacBook Pro › Forget",
      escape: .close
    )

    static let otherKey = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "exclamationmark", tone: .waiting),
      title: "This may not be your Studio",
      body:
        "It answered with a different key, as it does after Echo is installed again. Pair again only if you know that "
        + "happened.",
      secondary: ViewerAction(title: "Pair Again…", event: .pairAgain),
      action: ViewerAction(title: "Close", event: .close, isDefault: true),
      escape: .close
    )

    static let newer = ViewerMessage(
      device: "laptopcomputer",
      badge: ViewerBadge(symbol: "arrow.down", tone: .ended),
      title: "Update Echo to open Studio",
      body: "Studio has a newer Echo than this Mac. Download the update, then try again.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Download Update", event: .download, isDefault: true),
      escape: .close
    )

    static let older = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "arrow.down", tone: .ended),
      title: "Studio needs a newer Echo",
      body: "Studio has an older Echo than this Mac. Update it there, then try again.",
      secondary: ViewerAction(title: "Close", event: .close),
      action: ViewerAction(title: "Try Again", event: .again, isDefault: true),
      escape: .close
    )

    static let screenRecordingOff = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "record.circle", tone: .waiting),
      title: "Studio can't share its screen yet",
      body: "Someone on Studio needs to turn on Screen Recording for Echo. This window picks up by itself.",
      waiting: "Waiting for Studio…"
    )

    static let reopening = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "arrow.clockwise", tone: .waiting),
      title: "Echo is reopening on Studio",
      body: "Screen Recording is on. This window reconnects as soon as Echo is back.",
      waiting: "Reconnecting…"
    )

    static let pictureStopped = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "exclamationmark", tone: .ended),
      title: "The picture stopped on Studio",
      body: "Something went wrong on Studio's side.",
      action: ViewerAction(title: "Try Again", event: .retryPicture, isDefault: true),
      help: "If it keeps stopping, quit and reopen Echo on Studio."
    )

    static let cantDecode = ViewerMessage(
      device: "laptopcomputer",
      badge: ViewerBadge(symbol: "exclamationmark", tone: .ended),
      title: "This Mac can't show Studio's picture",
      body: "What arrived couldn't be shown here.",
      action: ViewerAction(title: "Try Again", event: .retryPicture, isDefault: true),
      help: "If it keeps failing, restart this Mac."
    )

    static let cantDraw = ViewerMessage(
      device: "laptopcomputer",
      badge: ViewerBadge(symbol: "exclamationmark", tone: .ended),
      title: "This Mac can't draw other screens",
      body: "Its graphics can't draw the picture Echo receives, so it can't open Studio.",
      action: ViewerAction(title: "Close", event: .close, isDefault: true),
      escape: .close
    )

    static let compare = ViewerMessage(
      title: "Check the code on Studio",
      body: "If Studio shows the same code, click They Match, then Allow on Studio.",
      codeLabel: "This Mac shows",
      code: "471 905",
      secondary: ViewerAction(title: "They Don't Match", event: .codesDiffer),
      action: ViewerAction(title: "They Match", event: .codesMatch, isDefault: true)
    )

    static let matched = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "checkmark", tone: .waiting),
      title: "Waiting for Studio",
      body: "Someone at Studio needs to click Allow.",
      waiting: "Code 471 905 matched"
    )

    static let codesDiffer = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "xmark", tone: .ended),
      title: "Nothing was shared",
      body:
        "The codes didn't match, so this Mac didn't connect. If they differ again, the Mac at that address may not be "
        + "Studio.",
      secondary: ViewerAction(title: "Try Again", event: .again),
      action: ViewerAction(title: "Close", event: .close, isDefault: true),
      escape: .close
    )

    static let locked = ViewerMessage(
      device: "macstudio",
      badge: ViewerBadge(symbol: "lock.fill", tone: .waiting),
      title: "Studio is locked",
      body: "Unlock it on Studio and the picture comes back by itself.",
      waiting: "Waiting for Studio to unlock…"
    )

    /// Every viewer state without a picture, one of each.
    static let everyState = [
      ended, cantReach, lost, notAllowed, lostPairing, otherKey, newer, older, screenRecordingOff, reopening,
      pictureStopped, cantDecode, cantDraw, compare, matched, codesDiffer, locked,
    ]

    /// A picture paused a moment ago, as the link went silent: dimmed, with Reconnecting in the header only.
    static var paused: ViewerChromeState {
      var state = controlling
      state.status = "Reconnecting"
      state.dot = .waiting
      state.mode = .watching
      state.canControl = false
      state.controlReturns = true
      state.showsStats = false
      state.statsLines = []
      state.dimmed = true
      return state
    }

    /// A picture paused by a reconnect that has lasted, so the line under the chip says what to check.
    static var stillReconnecting: ViewerChromeState {
      var state = paused
      state.reconnecting = "Reconnecting…"
      state.reconnectingDetail = "Still trying for up to 2 minutes. Make sure Studio is awake and online."
      return state
    }

    static let screenRecording = PermissionRowState(
      id: "screen",
      symbol: "rectangle.dashed.badge.record",
      title: "Screen & System Audio Recording",
      detail: "So your other Macs can see this screen.",
      status: .on("On")
    )

    /// Screen Recording asked for and off, in any state, for the previews of each.
    static func permission(_ status: PermissionRowState.Status) -> PermissionRowState {
      PermissionRowState(
        id: "screen",
        symbol: "rectangle.dashed.badge.record",
        title: "Screen & System Audio Recording",
        detail: "Off. Turn on Echo in Privacy & Security, then reopen.",
        hint: "Already on there? Remove Echo with −, then add it again.",
        isWarning: true,
        status: status
      )
    }

    static let screenRecordingTurnedDown = permission(.reopen("Reopen", allow: "Allow…"))

    static let accessibilityTurnedDown = PermissionRowState(
      id: "accessibility",
      symbol: "cursorarrow.click",
      title: "Accessibility",
      detail: "Off. Turn on Echo in Privacy & Security.",
      hint: "Already on there? Remove Echo with −, then add it again.",
      isWarning: true,
      status: .allow("Allow…")
    )

    static let accessibility = PermissionRowState(
      id: "accessibility",
      symbol: "cursorarrow.click",
      title: "Accessibility",
      detail: "So they can click and type here, and ⌘Space reaches them.",
      status: .allow("Allow…")
    )

    static let accessibilityOn = PermissionRowState(
      id: "accessibility",
      symbol: "cursorarrow.click",
      title: "Accessibility",
      detail: "So they can click and type here, and ⌘Space reaches them.",
      status: .on("On")
    )

    static let setup = SetupState(
      title: "Welcome to Echo",
      subtitle: "See and use your other Macs from this one.",
      thisMacTitle: "This Mac",
      share: SwitchRowState(
        title: "Share this Mac",
        detail: "Your other Macs can see and use it, after you approve them.",
        isOn: true
      ),
      shareProblem: nil,
      shareSymbol: "rectangle.on.rectangle",
      permissions: [screenRecording, accessibility],
      findingTitle: "Finding your Macs",
      tailscale: FinderRowState(
        symbol: "point.3.connected.trianglepath.dotted",
        title: "Tailscale",
        detail: "Found Studio and Work MacBook",
        on: "On",
        action: nil
      ),
      network: FinderRowState(
        symbol: "wifi",
        title: "Same network",
        detail: "Found Maya's iMac",
        on: "On",
        action: nil
      ),
      findingFootnote: "Your screen goes straight from Mac to Mac.",
      newMacsTitle: "New Macs",
      approveTitle: "You approve each Mac once",
      approveSymbol: "checkmark.shield",
      approveDetail: "The first time a Mac connects, this Mac asks you. After that it is remembered.",
      status: "Left to do: allow Accessibility.",
      later: "Later",
      done: "Done"
    )

    static let settings = SettingsState(
      paneTitles: [.sharing: "Sharing", .macs: "Macs", .picture: "Picture", .keyboard: "Keyboard", .about: "About"],
      share: SwitchRowState(title: "Share this Mac", detail: "Your approved Macs can see and use it.", isOn: true),
      shareProblem: nil,
      name: "MacBook Pro",
      nameSymbol: "laptopcomputer",
      nameDetail: "Other Macs see this name.",
      editName: "Edit…",
      editor: nil,
      newMacsTitle: "New Macs can",
      newMacsDetail: "Each new Mac still asks you first.",
      watchAndControl: "Watch and control",
      onlyWatch: "Only watch",
      newMacsControl: true,
      permissions: [screenRecording, accessibility],
      openAtLogin: SwitchRowState(title: "Open at login", detail: "Keeps Echo ready in the menu bar.", isOn: true),
      openAtLoginProblem: nil,
      remembered: [
        RememberedMac(
          id: "a",
          name: "Maya's iMac",
          detail: "Can control",
          symbol: "display",
          forgetQuestion: "Forget Maya's iMac?",
          forgetDetail: "It has to ask again, and be allowed here, before it opens this Mac.",
          forgetEvent: .forget("a")
        )
      ],
      rememberedEmpty: "None yet. A Mac you allow from the prompt is listed here.",
      rememberedFootnote: "These Macs open this one without asking. Forget one and it has to ask again.",
      forget: "Forget",
      opened: [
        RememberedMac(
          id: "c",
          name: "Studio",
          detail: "studio.tail1234.ts.net",
          symbol: "macstudio",
          forgetQuestion: "Forget Studio?",
          forgetDetail:
            "If Echo was installed again there, opening it pairs again with a code. Otherwise forget this Mac there too.",
          forgetEvent: .forgetOpened("c")
        )
      ],
      openedTitle: "Opened from this Mac",
      openedEmpty: "None yet.",
      openedFootnote:
        "This Mac opens these as paired. Forget one whose Echo was installed again, then open it to pair again.",
      others: [RememberedMac(id: "b", name: "Work MacBook", detail: "Sharing", symbol: "laptopcomputer")],
      othersTitle: "Other Macs",
      rememberedTitle: "Allowed to open this Mac",
      othersEmpty: "None found. Echo looks on Tailscale and your local network.",
      showStats: SwitchRowState(
        title: "Show stats",
        detail: "Delay, frames, size and data over the picture.",
        isOn: false
      ),
      systemShortcuts: SwitchRowState(
        title: "Send system shortcuts",
        detail: "⌘Space, ⌘Tab and Mission Control go to the other Mac.",
        isOn: true
      ),
      takeControl: ShortcutRowState(
        title: "Take or give back control",
        detail: nil,
        keys: "⌘ Esc",
        isRecording: false,
        recordLabel: "Change the control shortcut",
        reset: nil
      ),
      keyboardFootnote: "Sending system shortcuts needs Accessibility on this Mac. It is on.",
      appName: "Echo",
      version: "Version 1.0 (1)",
      aboutNote: "Your screen goes straight from Mac to Mac.\nEcho has no account and no servers."
    )

    static let approval = ApprovalState(
      title: "Maya's iMac wants to use this Mac",
      message: "Allow it only if you are expecting it.",
      codeLabel: "Check that Maya's iMac shows the same code",
      code: "471 905",
      control: "Let it control this Mac",
      controls: true,
      remember: "Remember this Mac",
      remembers: true,
      deny: "Don't Allow",
      allow: "Allow",
      countdown: "Closes in 0:52 if you don't answer."
    )

    /// The prompt in its last ten seconds.
    static var approvalUrgent: ApprovalState {
      var state = approval
      state.countdown = "Closes in 0:08 if you don't answer."
      state.urgent = true
      return state
    }

    /// The prompt held a moment after nobody answered in time.
    static var approvalRanOut: ApprovalState {
      var state = approval
      state.title = "No answer in time"
      state.message = "Maya's iMac wasn't let in. It can ask again."
      state.ranOut = true
      return state
    }

    static let banner = BannerState(
      title: "Maya's iMac is connected",
      detail: "Controlling this Mac · since 10:31",
      stop: "Stop"
    )

    /// Screen Recording off here, never asked for.
    static let bannerNoPicture = BannerState(
      title: "MacBook Pro can't see this screen",
      detail: "Connected · since 10:31",
      stop: "Stop",
      fix: BannerState.Fix(
        line: "Echo needs Screen Recording to share it.",
        action: RowAction(title: "Allow…", event: .allow("screenRecording")),
        isPrimary: true
      )
    )

    /// Accessibility off here, for a Mac allowed to control.
    static let bannerWatchingOnly = BannerState(
      title: "MacBook Pro is connected",
      detail: "Watching only · since 10:31",
      stop: "Stop",
      fix: BannerState.Fix(
        line: "To let it control this Mac, turn on Accessibility for Echo.",
        action: RowAction(title: "Allow…", event: .allow("accessibility")),
        isPrimary: false
      )
    )

    static let macs = [
      PanelMac(
        id: "imac",
        name: "Maya's iMac",
        detail: "Sharing",
        symbol: "display",
        dot: .live,
        hint: nil,
        isDimmed: false,
        reach: .open,
        open: "Open"
      ),
      PanelMac(
        id: "studio",
        name: "Studio",
        detail: "Sharing",
        symbol: "macstudio",
        dot: .live,
        hint: nil,
        isDimmed: false,
        reach: .open,
        open: "Open"
      ),
      PanelMac(
        id: "work",
        name: "Work MacBook",
        detail: "Not sharing",
        symbol: "laptopcomputer",
        dot: nil,
        hint: "Turn on sharing on Work MacBook to open it",
        isDimmed: false,
        reach: .closed,
        open: "Open"
      ),
      PanelMac(
        id: "air",
        name: "Old MacBook Air",
        detail: "Offline",
        symbol: "laptopcomputer",
        dot: nil,
        hint: "Offline. Wake it, or check Tailscale.",
        isDimmed: true,
        reach: .closed,
        open: "Open"
      ),
    ]

    /// Setup with everything done.
    static let setupReady: SetupState = {
      var ready = setup
      ready.permissions = [screenRecording, accessibilityOn]
      ready.status = "Ready. Echo is in the menu bar."
      ready.later = nil
      return ready
    }()

    static let nothingNearby = FinderRowState(
      symbol: "wifi",
      title: "Same network",
      detail: "None yet. On the other Mac, open Echo and turn on Share this Mac.",
      on: nil,
      action: nil
    )

    /// Setup on a Mac without Tailscale, with nothing found nearby.
    static let setupNoTailscale: SetupState = {
      var state = setup
      state.tailscale = FinderRowState(
        symbol: "point.3.connected.trianglepath.dotted",
        title: "Tailscale",
        detail: "Finds your Macs anywhere, not only on this network.",
        on: nil,
        action: RowAction(title: "Get Tailscale", event: .getTailscale)
      )
      state.network = nothingNearby
      return state
    }()

    /// Setup with Tailscale and no other Mac online yet.
    static let setupNoneOnline: SetupState = {
      var state = setupReady
      state.tailscale = FinderRowState(
        symbol: "point.3.connected.trianglepath.dotted",
        title: "Tailscale",
        detail: "No other Macs online yet. Sign in to the same account on each.",
        on: nil,
        action: RowAction(title: "Open Tailscale", event: .openTailscale)
      )
      state.network = nothingNearby
      return state
    }()

    static let cantListen = WarningRowState(
      text: "Sharing couldn't start. Another copy of Echo may be open.",
      action: RowAction(title: "Try Again", event: .share(true))
    )

    static let openAtLoginProblem = WarningRowState(
      text: "Echo needs to be in Applications for this.",
      action: RowAction(title: "Show in Finder", event: .showInFinder)
    )

    /// Setup when sharing couldn't start and both permissions were turned down.
    static let setupCantListen: SetupState = {
      var state = setup
      state.share.isOn = false
      state.shareProblem = cantListen
      state.permissions = [screenRecordingTurnedDown, accessibilityTurnedDown]
      state.status = "Left to do: allow Screen & System Audio Recording and Accessibility."
      return state
    }()

    /// Settings with both permissions turned down.
    /// Settings recording another control shortcut, after one macOS keeps was typed.
    static let settingsRecording: SettingsState = {
      var state = settings
      state.takeControl.detail = "macOS keeps ⌘Tab for itself."
      state.takeControl.keys = "Type a shortcut"
      state.takeControl.isRecording = true
      return state
    }()

    /// Settings with another control shortcut chosen.
    static let settingsOwnShortcut: SettingsState = {
      var state = settings
      state.takeControl.keys = "⌃⌥ C"
      state.takeControl.reset = "Use ⌘Esc"
      return state
    }()

    static let settingsTurnedDown: SettingsState = {
      var state = settings
      state.permissions = [screenRecordingTurnedDown, accessibilityTurnedDown]
      return state
    }()

    /// Settings when sharing couldn't start and Open at login didn't change.
    static let settingsWarnings: SettingsState = {
      var state = settings
      state.share.isOn = false
      state.shareProblem = cantListen
      state.openAtLogin.isOn = false
      state.openAtLoginProblem = openAtLoginProblem
      return state
    }()

    static let panelInUse = PanelState(
      shareTitle: "Share this Mac",
      shareDetail: "On. Macs you approved can open it.",
      isSharing: true,
      callout: nil,
      problemLine: nil,
      person: PanelPerson(name: "Maya's iMac", symbol: "display", detail: "Controlling · since 10:31", stop: "Stop"),
      section: "Your Macs",
      macs: macs,
      isLooking: false,
      lookingTitle: "Looking for your Macs…",
      emptyTitle: "No other Macs yet",
      emptyDetail: "On your other Mac, open Echo and turn on Share this Mac.",
      openSetup: "Open Setup",
      settings: "Settings…",
      settingsKeys: "⌘,",
      settingsKey: ",",
      quit: "Quit Echo",
      quitKeys: "⌘Q",
      quitKey: "q"
    )

    /// A Mac allowed to control, with Accessibility off here.
    static var panelWatchingOnly: PanelState {
      var state = panelInUse
      state.person = PanelPerson(
        name: "MacBook Pro",
        symbol: "laptopcomputer",
        detail: "Watching only · since 10:31",
        stop: "Stop",
        fix: "To let it control this Mac, turn on Accessibility for Echo."
      )
      return state
    }

    static var panelOpening: PanelState {
      var state = panelInUse
      state.person = nil
      state.macs[0].detail = "Connecting…"
      state.macs[0].dot = nil
      state.macs[0].reach = .opening
      return state
    }

    /// Sharing off, and no other Mac found.
    static var panelEmpty: PanelState {
      var state = panelInUse
      state.shareDetail = "Off. No other Mac can see it."
      state.isSharing = false
      state.person = nil
      state.macs = []
      return state
    }

    /// The list empty while a look is under way.
    static var panelLooking: PanelState {
      var state = panelEmpty
      state.isLooking = true
      return state
    }

    static var panelCantListen: PanelState {
      var state = panelEmpty
      state.callout = PanelCallout(
        title: "Sharing couldn't start",
        detail: "Another copy of Echo may be open. Quit it, then try again.",
        actions: [.init(title: "Try Again", event: .share(true), isPrimary: true)]
      )
      state.macs = [macs[1]]
      return state
    }

    static var panelPairAgain: PanelState {
      var state = panelCantListen
      state.shareDetail = "On. Macs you approved can open it."
      state.isSharing = true
      state.callout = PanelCallout(
        title: "Pair your Macs again",
        detail: "Echo keeps this Mac's key safer now, so earlier pairings ended.",
        actions: [.init(title: "Show Macs", event: .showMacs), .init(title: "Done", event: .pairAgainSeen)]
      )
      return state
    }

    static var panelReopenFailed: PanelState {
      var state = panelCantListen
      state.callout = PanelCallout(
        title: "Echo couldn't reopen",
        detail: "Quit it, then open it again.",
        actions: [.init(title: "Quit Echo", event: .quit)]
      )
      return state
    }

    /// Studio open here: every other Mac that opens says Switch; one answered with another key; one offline,
    /// under the pointer.
    static var panelVisiting: PanelState {
      var state = panelInUse
      state.person = nil
      state.macs[0].open = "Switch"
      state.macs[1].detail = "Open here"
      state.macs[1].dot = .open
      state.macs[1].open = "Show"
      state.macs[2] = PanelMac(
        id: "work",
        name: "Work MacBook",
        detail: "Not the Mac you paired",
        symbol: "laptopcomputer",
        dot: .caution,
        hint: nil,
        isDimmed: false,
        reach: .open,
        open: "Check…"
      )
      state.macs[3].detail = "Offline. Wake it, or check Tailscale."
      return state
    }
  }
#endif
