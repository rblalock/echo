#if DEBUG
  import SwiftUI

  extension PreviewStates {
    static let thisMacShared = ThisMacState(
      heading: "This Mac",
      name: "MacBook Pro",
      symbol: "laptopcomputer",
      line: "Shared",
      needsFix: false,
      isSharing: true,
      shareLabel: "Share this Mac",
      person: nil,
      callout: nil,
      problemLine: nil
    )

    static var thisMacNotShared: ThisMacState {
      var row = thisMacShared
      row.line = "Not shared"
      row.isSharing = false
      return row
    }

    /// isswork controlling this Mac.
    static var thisMacUsed: ThisMacState {
      var row = thisMacShared
      row.person = PanelPerson(
        name: "isswork",
        symbol: "laptopcomputer",
        detail: "Controlling · since 20:47",
        stop: "Stop"
      )
      return row
    }

    /// Shared, with Screen Recording off.
    static var thisMacNeedsRecording: ThisMacState {
      var row = thisMacShared
      row.line = "Needs Screen Recording"
      row.needsFix = true
      return row
    }

    /// Shared, with Accessibility off, and a Mac watching it.
    static var thisMacCantControl: ThisMacState {
      var row = thisMacShared
      row.line = "Can't be controlled yet"
      row.needsFix = true
      row.person = panelWatchingOnly.person
      return row
    }

    static var thisMacCantStart: ThisMacState {
      var row = thisMacNotShared
      row.callout = panelCantListen.callout
      return row
    }

    /// The other Macs, isswork chosen, with an offline one.
    static let sidebarMacs = [
      PanelMac(
        id: "isswork",
        name: "isswork",
        detail: "Sharing",
        symbol: "laptopcomputer",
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
      macs[3],
    ]

    static let sidebarToggle = SidebarToggleState(show: "Show Sidebar", hide: "Hide Sidebar", keys: "⌃⌘S")

    static let sidebarHome = SidebarState(
      mode: .shown,
      overlay: false,
      topBand: WindowChrome.titleBand,
      thisMac: thisMacShared,
      macsHeading: "Your Macs",
      macs: sidebarMacs,
      selected: .mac("isswork"),
      isLooking: false,
      lookingTitle: "Looking for your Macs…",
      add: "Add a Mac…",
      settings: "Settings",
      editor: nil,
      rename: "Rename",
      editLook: "Edit Name and Icon…",
      toggle: sidebarToggle
    )

    /// isswork renamed in place in its row.
    static var sidebarRenaming: SidebarState {
      var state = sidebarHome
      state.editor = editorNamed
      state.editor?.place = .inPlace
      state.editor?.target = .mac("isswork")
      return state
    }

    /// This Mac's name and icon being changed in the editor on its row.
    static var sidebarEditingThisMac: SidebarState {
      var state = sidebarHome
      state.editor = editorOwnName
      return state
    }

    /// Studio open here and controlled.
    static var sidebarVisiting: SidebarState {
      var state = sidebarHome
      state.selected = .mac("studio")
      state.macs[1].detail = "Controlling"
      state.macs[1].dot = .open
      return state
    }

    static var sidebarLooking: SidebarState {
      var state = sidebarHome
      state.thisMac = thisMacNotShared
      state.macs = []
      state.selected = nil
      state.isLooking = true
      return state
    }

    static var sidebarNoMacs: SidebarState {
      var state = sidebarLooking
      state.isLooking = false
      state.selected = .add
      return state
    }

    static var sidebarInUse: SidebarState {
      var state = sidebarHome
      state.thisMac = thisMacUsed
      return state
    }

    static var sidebarNeedsRecording: SidebarState {
      var state = sidebarHome
      state.thisMac = thisMacNeedsRecording
      return state
    }

    static var sidebarCantControl: SidebarState {
      var state = sidebarHome
      state.thisMac = thisMacCantControl
      return state
    }

    static var sidebarCantStart: SidebarState {
      var state = sidebarHome
      state.thisMac = thisMacCantStart
      return state
    }

    static var sidebarNoKey: SidebarState {
      var state = sidebarNoMacs
      state.thisMac.problemLine = "This Mac's key couldn't be read. Restart it, then open Echo."
      return state
    }

    static let sidebars = [
      PreviewSample(name: "Shared, isswork chosen", state: sidebarHome),
      PreviewSample(name: "Studio open here", state: sidebarVisiting),
      PreviewSample(name: "isswork renamed in place", state: sidebarRenaming),
      PreviewSample(name: "This Mac's name and icon", state: sidebarEditingThisMac),
      PreviewSample(name: "Someone using this Mac", state: sidebarInUse),
      PreviewSample(name: "Needs Screen Recording", state: sidebarNeedsRecording),
      PreviewSample(name: "Can't be controlled yet", state: sidebarCantControl),
      PreviewSample(name: "Sharing couldn't start", state: sidebarCantStart),
      PreviewSample(name: "Looking", state: sidebarLooking),
      PreviewSample(name: "No Macs, Add chosen", state: sidebarNoMacs),
      PreviewSample(name: "No key", state: sidebarNoKey),
    ]
  }
#endif
