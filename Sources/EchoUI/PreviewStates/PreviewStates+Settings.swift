#if DEBUG
  import SwiftUI

  extension PreviewStates {
    static let settingsSidebar = SettingsSidebarState(
      mode: .shown,
      toggle: sidebarToggle,
      thisMac: ThisMacSummary(name: "issBook", symbol: "laptopcomputer", status: "Sharing", isSharing: true),
      sections: [
        SettingsSectionRow(section: .sharing, title: "Sharing"),
        SettingsSectionRow(section: .macs, title: "Macs"),
        SettingsSectionRow(section: .picture, title: "Picture"),
        SettingsSectionRow(section: .keyboard, title: "Keyboard"),
        SettingsSectionRow(section: .about, title: "About"),
      ],
      selected: .sharing,
      label: "Settings sections",
      version: "Echo 0.1.0"
    )

    /// This Mac not shared.
    static var settingsSidebarNotShared: SettingsSidebarState {
      var sidebar = settingsSidebar
      sidebar.thisMac.status = "Not shared"
      sidebar.thisMac.isSharing = false
      return sidebar
    }

    static let settingsSharing = SharingPageState(
      name: "issBook",
      symbol: "laptopcomputer",
      nameDetail: "Your other Macs see this name and icon.",
      edit: "Edit…",
      editor: nil,
      sharingTitle: "Sharing",
      share: SwitchRowState(
        title: "Share this Mac",
        detail: "Your approved Macs can see and use it.",
        isOn: true,
        symbol: "rectangle.on.rectangle"
      ),
      shareProblem: nil,
      newMacs: NewMacsRowState(
        title: "New Macs can",
        detail: "Each new Mac still asks you first.",
        symbol: "checkmark.shield",
        watchAndControl: "Watch and control",
        onlyWatch: "Only watch",
        control: true
      ),
      openAtLogin: SwitchRowState(
        title: "Open at login",
        detail: "Keeps Echo ready in the menu bar.",
        isOn: true,
        symbol: "power"
      ),
      openAtLoginProblem: nil,
      permissionsTitle: "Permissions",
      permissions: [screenRecording, accessibility]
    )

    /// Both permissions asked for and still off.
    static var settingsTurnedDown: SharingPageState {
      var page = settingsSharing
      page.permissions = [screenRecordingTurnedDown, accessibilityTurnedDown]
      return page
    }

    /// Sharing that couldn't start, and Open at login that didn't change.
    static var settingsWarnings: SharingPageState {
      var page = settingsSharing
      page.share.isOn = false
      page.shareProblem = cantListen
      page.openAtLogin.isOn = false
      page.openAtLoginProblem = openAtLoginProblem
      return page
    }

    /// This Mac's name and icon being changed in the editor.
    static var settingsEditingThisMac: SharingPageState {
      var page = settingsSharing
      page.editor = editorOwnName
      return page
    }

    static let settingsMacs = MacsPageState(
      allowed: MacListState(
        title: "Allowed to open this Mac",
        macs: [
          RememberedMac(
            id: "allowed isswork",
            name: "isswork",
            detail: "Can control",
            symbol: "laptopcomputer",
            forgetQuestion: "Forget isswork?",
            forgetDetail: "It has to ask again, and be allowed here, before it opens this Mac.",
            forgetEvent: .forget("isswork")
          ),
          RememberedMac(
            id: "allowed studio",
            name: "Studio",
            detail: "Can watch",
            symbol: "macstudio",
            forgetQuestion: "Forget Studio?",
            forgetDetail: "It has to ask again, and be allowed here, before it opens this Mac.",
            forgetEvent: .forget("studio")
          ),
        ],
        empty: "None yet. A Mac you allow from the prompt is listed here.",
        footnote: "These Macs open this one without asking. Forget one and it has to ask again."
      ),
      opened: MacListState(
        title: "Opened from this Mac",
        macs: [
          RememberedMac(
            id: "opened isswork",
            name: "isswork",
            detail: "isswork.tail1234.ts.net",
            symbol: "laptopcomputer",
            forgetQuestion: "Forget isswork?",
            forgetDetail:
              "If Echo was installed again there, opening it pairs again with a code. Otherwise forget this Mac there too.",
            forgetEvent: .forgetOpened("isswork")
          )
        ],
        empty: "None yet. A Mac you open from the menu bar is listed here once paired.",
        footnote:
          "This Mac opens these as paired. Forget one whose Echo was installed again, then open it to pair again."
      ),
      others: MacListState(
        title: "Other Macs",
        macs: [RememberedMac(id: "work", name: "Work MacBook", detail: "Sharing", symbol: "laptopcomputer")],
        empty: "None found. Echo looks on Tailscale and your local network.",
        footnote: nil
      ),
      forget: "Forget"
    )

    /// No Mac in any list.
    static var settingsNoMacs: MacsPageState {
      var page = settingsMacs
      page.allowed.macs = []
      page.opened.macs = []
      page.others.macs = []
      return page
    }

    static let settingsPicture = PicturePageState(
      title: "While you watch",
      showStats: SwitchRowState(
        title: "Show stats",
        detail: "Delay, frames, size and data over the picture.",
        isOn: false,
        symbol: "waveform.path.ecg"
      )
    )

    static let settingsKeyboard = KeyboardPageState(
      shortcut: ShortcutCardState(
        keys: ["⌘", "Esc"],
        spoken: "⌘Esc",
        isRecording: false,
        title: "Take or give back control",
        detail: nil,
        change: "Change Shortcut…",
        reset: nil
      ),
      title: "While you control",
      systemShortcuts: SwitchRowState(
        title: "Send system shortcuts",
        detail: "⌘Space, ⌘Tab and Mission Control go to the other Mac.",
        isOn: true,
        symbol: "keyboard"
      ),
      footnote: "Sending system shortcuts needs Accessibility on this Mac. It is on."
    )

    /// Recording another control shortcut, after one macOS keeps was typed.
    static var settingsRecording: KeyboardPageState {
      var page = settingsKeyboard
      page.shortcut.keys = ["Type a shortcut"]
      page.shortcut.spoken = "Type a shortcut"
      page.shortcut.isRecording = true
      page.shortcut.detail = "macOS keeps ⌘Tab for itself."
      page.shortcut.change = "Cancel"
      return page
    }

    /// Another control shortcut chosen.
    static var settingsOwnShortcut: KeyboardPageState {
      var page = settingsKeyboard
      page.shortcut.keys = ["⌃", "⌥", "C"]
      page.shortcut.spoken = "⌃⌥C"
      page.shortcut.reset = "Use ⌘Esc"
      return page
    }

    static let settingsAbout = AboutPageState(
      name: "Echo",
      version: "Version 0.1.0 (77)",
      note: "Your screen goes straight from Mac to Mac.\nEcho has no account and no servers.",
      checksForUpdates: SwitchRowState(
        title: "Check for updates automatically",
        detail: "Once a day, when the window opens.",
        isOn: true,
        symbol: "arrow.triangle.2.circlepath"
      )
    )

    /// Settings turned to `section`, with every section's page as given.
    static func settings(
      _ section: SettingsSection,
      sharing: SharingPageState = settingsSharing,
      macs: MacsPageState = settingsMacs,
      keyboard: KeyboardPageState = settingsKeyboard,
      sidebar: SettingsSidebarState = settingsSidebar
    ) -> SettingsState {
      let pages = [
        SettingsPage(
          section: .sharing,
          title: "Sharing",
          lead: "Who can see and use this Mac, and what Echo needs from macOS.",
          content: .sharing(sharing)
        ),
        SettingsPage(
          section: .macs,
          title: "Macs",
          lead: "The Macs that open this one, and the ones it opens.",
          content: .macs(macs)
        ),
        SettingsPage(
          section: .picture,
          title: "Picture",
          lead: "How the other Mac’s screen is shown here.",
          content: .picture(settingsPicture)
        ),
        SettingsPage(
          section: .keyboard,
          title: "Keyboard",
          lead: "Your shortcut for control, and which keys go across.",
          content: .keyboard(keyboard)
        ),
        SettingsPage(section: .about, title: "About", lead: nil, content: .about(settingsAbout)),
      ]
      var shown = sidebar
      shown.selected = section
      return SettingsState(
        sidebar: shown,
        title: "Settings",
        sectionTitle: pages.first { $0.section == section }?.title ?? "",
        pages: pages,
        windowButtons: MainLayout.windowButtons
      )
    }

    static let settingsHome = settings(.sharing)

    /// Keyboard with the sidebar folded away.
    static var settingsFolded: SettingsState {
      var state = settings(.keyboard)
      state.sidebar.mode = .hidden
      return state
    }

    /// Each section, and each state of one worth seeing.
    static let settingsSections: [PreviewSample<SettingsState>] = [
      PreviewSample(name: "Sharing", state: settingsHome),
      PreviewSample(
        name: "Sharing, off",
        state: settings(.sharing, sharing: settingsWarnings, sidebar: settingsSidebarNotShared)
      ),
      PreviewSample(name: "Sharing, permissions off", state: settings(.sharing, sharing: settingsTurnedDown)),
      PreviewSample(name: "Macs", state: settings(.macs)),
      PreviewSample(name: "Macs, none", state: settings(.macs, macs: settingsNoMacs)),
      PreviewSample(name: "Picture", state: settings(.picture)),
      PreviewSample(name: "Keyboard", state: settings(.keyboard)),
      PreviewSample(name: "Keyboard, recording", state: settings(.keyboard, keyboard: settingsRecording)),
      PreviewSample(name: "Keyboard, another shortcut", state: settings(.keyboard, keyboard: settingsOwnShortcut)),
      PreviewSample(name: "About", state: settings(.about)),
      PreviewSample(name: "Folded", state: settingsFolded),
    ]
  }
#endif
