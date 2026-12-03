#if DEBUG
  /// States for previews, in the words the app uses.
  enum PreviewStates {
    static let controlling = ViewerChromeState(
      name: "isswork",
      status: "Controlling",
      dot: .blue,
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
      modeKeys: "⌘ Esc",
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
      controlNote: ControlNote(lead: "Your keys and clicks go to isswork", keys: "⌘ Esc", tail: "gives back"),
      statsLines: [
        StatsLine(label: "Delay", value: "18 ms"),
        StatsLine(label: "Frames", value: "60 fps"),
        StatsLine(label: "Picture", value: "2880 × 1800"),
        StatsLine(label: "Data", value: "6.2 MB/s"),
        StatsLine(label: "Round trip", value: "4 ms"),
      ]
    )

    static let waiting = ViewerMessage(
      symbol: nil,
      isBusy: false,
      title: "Approve on isswork",
      body: "Check that it shows the same code, then click They Match here and Allow there.",
      code: "471905",
      action: ViewerAction(title: "They Match", event: .codesMatch, isDefault: true)
    )

    static let screenRecording = PermissionRowState(
      id: "screen",
      symbol: "rectangle.dashed.badge.record",
      title: "Screen Recording",
      detail: "So your other Macs can see this screen.",
      status: .on("On")
    )

    /// Screen Recording in any state, for the previews of each.
    static func permission(_ status: PermissionRowState.Status) -> PermissionRowState {
      PermissionRowState(
        id: "screen",
        symbol: "rectangle.dashed.badge.record",
        title: "Screen Recording",
        detail: "Turned down. Open Settings, turn Echo on, then reopen it.",
        status: status
      )
    }

    static let accessibility = PermissionRowState(
      id: "accessibility",
      symbol: "cursorarrow.click",
      title: "Accessibility",
      detail: "So they can click and type here, and ⌘Space reaches them.",
      status: .allow("Allow…")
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
      shareSymbol: "rectangle.on.rectangle",
      permissions: [screenRecording, accessibility],
      findingTitle: "Finding your Macs",
      tailscale: FinderRowState(
        symbol: "point.3.connected.trianglepath.dotted",
        title: "Tailscale",
        detail: "Found isswork",
        on: "On"
      ),
      network: FinderRowState(symbol: "wifi", title: "Same network", detail: "Found Studio", on: "On"),
      findingFootnote: "Your screen goes straight from Mac to Mac.",
      newMacsTitle: "New Macs",
      approveTitle: "You approve each Mac once",
      approveSymbol: "checkmark.shield",
      approveDetail: "The first time a Mac connects, this Mac asks you. After that it is remembered.",
      status: "One thing left: allow Accessibility.",
      later: "Later",
      done: "Done"
    )

    static let settings = SettingsState(
      paneTitles: [.sharing: "Sharing", .macs: "Macs", .picture: "Picture", .keyboard: "Keyboard", .about: "About"],
      share: SwitchRowState(title: "Share this Mac", detail: "Your approved Macs can see and use it.", isOn: true),
      nameTitle: "Shown to your other Macs as",
      name: "issBook",
      newMacsTitle: "New Macs can",
      newMacsDetail: "Each new Mac still asks you first.",
      watchAndControl: "Watch and control",
      onlyWatch: "Only watch",
      newMacsControl: true,
      permissions: [screenRecording, accessibility],
      openAtLogin: SwitchRowState(title: "Open at login", detail: "Keeps Echo ready in the menu bar.", isOn: true),
      remembered: [
        RememberedMac(
          id: "a",
          name: "issBook",
          detail: "Can control",
          symbol: "laptopcomputer",
          forgetQuestion: "Forget issBook?",
          forgetDetail: "It has to ask again before it opens this Mac.",
          forgetEvent: .forget("a")
        )
      ],
      rememberedEmpty: "No Mac yet.",
      rememberedFootnote: "These Macs may open this one without asking. Forget one and it has to ask again.",
      forget: "Forget",
      opened: [
        RememberedMac(
          id: "c",
          name: "isswork",
          detail: "isswork.tail1234.ts.net",
          symbol: "laptopcomputer",
          forgetQuestion: "Forget isswork?",
          forgetDetail: "Opening it again pairs again, with a code on both Macs.",
          forgetEvent: .forgetOpened("c")
        )
      ],
      openedTitle: "Opened from this Mac",
      openedEmpty: "None yet.",
      openedFootnote: "This Mac opens these as paired. Forget one to pair with it again.",
      others: [RememberedMac(id: "b", name: "studio", detail: "Sharing", symbol: "desktopcomputer")],
      othersTitle: "Other Macs",
      rememberedTitle: "Allowed to open this Mac",
      othersEmpty: "No other Mac found.",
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
      takeControlTitle: "Take or give back control",
      takeControlKeys: "⌘ Esc",
      keyboardFootnote: "Sending system shortcuts needs Accessibility on this Mac. It is on.",
      appName: "Echo",
      version: "Version 1.0 (1)",
      aboutNote: "Your screen goes straight from Mac to Mac.\nEcho has no account and no servers."
    )

    static let approval = ApprovalState(
      title: "isswork wants to use this Mac",
      message: "It is one of your Macs on Tailscale. Allow it only if you are expecting it.",
      codeLabel: "Check that isswork shows",
      code: "471905",
      control: "Let it control this Mac",
      controls: true,
      remember: "Remember this Mac",
      remembers: true,
      deny: "Don't Allow",
      allow: "Allow",
      countdown: "Closes in 0:52 if you don't answer."
    )

    static let banner = BannerState(
      title: "isswork is connected",
      detail: "Controlling this Mac · since 10:31",
      stop: "Stop"
    )

    static let macs = [
      PanelMac(
        id: "imac",
        name: "Maya's iMac",
        detail: "Sharing",
        symbol: "display",
        isSharing: true,
        isDimmed: false,
        reach: .open,
        open: "Open"
      ),
      PanelMac(
        id: "studio",
        name: "Studio",
        detail: "Sharing",
        symbol: "macstudio",
        isSharing: true,
        isDimmed: false,
        reach: .open,
        open: "Open"
      ),
      PanelMac(
        id: "work",
        name: "Work MacBook",
        detail: "Not sharing",
        symbol: "laptopcomputer",
        isSharing: false,
        isDimmed: false,
        reach: .closed,
        open: "Open"
      ),
      PanelMac(
        id: "air",
        name: "Old MacBook Air",
        detail: "Offline",
        symbol: "laptopcomputer",
        isSharing: false,
        isDimmed: true,
        reach: .closed,
        open: "Open"
      ),
    ]

    /// Setup with everything done.
    static let setupReady: SetupState = {
      var ready = setup
      ready.permissions = [screenRecording, accessibility]
      ready.status = "Ready. Echo is in the menu bar."
      ready.later = nil
      return ready
    }()

    static let panelInUse = PanelState(
      shareTitle: "Share this Mac",
      shareDetail: "On. Macs you approved can open it.",
      isSharing: true,
      problem: nil,
      person: PanelPerson(name: "Maya's iMac", symbol: "display", detail: "Controlling · since 10:31", stop: "Stop"),
      section: "Your Macs",
      macs: macs,
      empty: "No other Macs found yet.",
      settings: "Settings…",
      settingsKeys: "⌘,",
      settingsKey: ",",
      quit: "Quit Echo",
      quitKeys: "⌘Q",
      quitKey: "q"
    )

    static var panelOpening: PanelState {
      var state = panelInUse
      state.person = nil
      state.macs[0].detail = "Connecting…"
      state.macs[0].isSharing = false
      state.macs[0].reach = .opening
      return state
    }

    static let stats = StatsState(lines: [
      StatsLine(label: "Frames", value: "58 a second"),
      StatsLine(label: "Glass to glass", value: "41 ms, slowest 63 ms"),
      StatsLine(label: "Encode", value: "17 ms"),
      StatsLine(label: "Network", value: "9 ms"),
      StatsLine(label: "Decode", value: "5 ms"),
      StatsLine(label: "Present", value: "8 ms"),
      StatsLine(label: "Received", value: "2.1 MB a second"),
      StatsLine(label: "Round trip", value: "0.4 ms"),
      StatsLine(label: "Quality", value: "QP 30"),
    ])

  }
#endif
