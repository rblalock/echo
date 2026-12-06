#if DEBUG
  import SwiftUI

  extension PreviewStates {
    static let sharingPage = MacPageState(
      id: "isswork",
      symbol: "laptopcomputer",
      badge: ViewerBadge(symbol: "checkmark", tone: .ready),
      name: "isswork",
      line: "Reached over Tailscale",
      open: "Open isswork",
      canOpen: true,
      isDimmed: false,
      note: "Last opened today at 20:47",
      edit: "Edit Name and Icon…"
    )

    static var notAskedPage: MacPageState {
      var page = sharingPage
      page.badge = nil
      page.line = "Looking…"
      page.note = "Not opened from this Mac yet"
      return page
    }

    static var neverPairedPage: MacPageState {
      var page = sharingPage
      page.line = "On this network"
      page.note = "Opening it asks isswork to allow this Mac."
      return page
    }

    static let offlinePage = MacPageState(
      id: "air",
      symbol: "laptopcomputer",
      badge: ViewerBadge(symbol: "minus", tone: .ended),
      name: "Old MacBook Air",
      line: "Offline",
      open: "Offline",
      canOpen: false,
      isDimmed: true,
      note: "Wake it, or check Tailscale.",
      edit: "Edit Name and Icon…"
    )

    static let notSharingPage = MacPageState(
      id: "work",
      symbol: "laptopcomputer",
      badge: ViewerBadge(symbol: "minus", tone: .ended),
      name: "Work MacBook",
      line: "Not sharing",
      open: "Not Sharing",
      canOpen: false,
      isDimmed: false,
      note: "Turn on sharing on Work MacBook to open it",
      edit: "Edit Name and Icon…"
    )

    static let notPairedPage = MacPageState(
      id: "work",
      symbol: "laptopcomputer",
      badge: ViewerBadge(symbol: "exclamationmark", tone: .waiting),
      name: "Work MacBook",
      line: "Not the Mac you paired",
      open: "Check…",
      canOpen: true,
      isDimmed: false,
      note: nil,
      edit: "Edit Name and Icon…"
    )

    /// isswork's page while its name and icon are being changed from it.
    static var editingPage: MacPageState {
      var page = sharingPage
      page.name = editorNamed.name
      page.symbol = editorNamed.icon.symbol
      page.editor = editorNamed
      page.editor?.place = .onPage
      page.editor?.target = .mac("isswork")
      return page
    }

    static let macPages = [
      sharingPage, editingPage, notAskedPage, neverPairedPage, offlinePage, notSharingPage, notPairedPage,
    ]

    static let noMacsPage = EmptyPageState(
      title: "No other Macs yet",
      detail:
        "On your other Mac, open Echo and turn on Share this Mac. It shows up here when both are on Tailscale or the "
        + "same network.",
      openSetup: "Open Setup",
      lookAgain: "Look Again"
    )

    static var addPage: EmptyPageState {
      var page = noMacsPage
      page.title = "Add a Mac"
      return page
    }

    static var noKeyPage: EmptyPageState {
      var page = noMacsPage
      page.lookAgain = nil
      return page
    }

    static let emptyPages = [noMacsPage, addPage, noKeyPage]

    /// Connecting, in the card, with Cancel under it.
    static let connecting = ViewerMessage(
      isBusy: true,
      title: "Connecting to isswork",
      body: "This takes a moment the first time.",
      secondary: ViewerAction(title: "Cancel", event: .leave)
    )

    /// Connecting that has lasted, saying what to check.
    static let stillConnecting = ViewerMessage(
      isBusy: true,
      title: "Still connecting to isswork",
      body: "Make sure isswork is awake and online.",
      secondary: ViewerAction(title: "Cancel", event: .leave)
    )

    static let switchPrompt = SwitchPromptState(
      title: "Leave Studio for isswork?",
      line: "One Mac at a time: Studio is told you left.",
      stay: "Stay",
      confirm: "Switch"
    )

    static let hint = ControlHintState(keys: "⌘ Esc", words: "takes control", visit: 1)

    static let headerHome = HeaderState(
      name: "isswork",
      status: "Sharing",
      dot: .live,
      controls: nil,
      leave: nil,
      pulse: 0
    )

    static var headerConnecting: HeaderState {
      var header = headerHome
      header.status = "Connecting…"
      header.dot = .waiting
      return header
    }

    static var headerChecking: HeaderState {
      var header = headerConnecting
      header.status = "Waiting for approval"
      header.leave = "Cancel"
      return header
    }

    /// Studio on the stage, controlled.
    static var headerOnStage: HeaderState {
      var header = headerHome
      header.name = "Studio"
      header.status = "Controlling"
      header.dot = .acting
      header.controls = controlling
      header.leave = "Disconnect"
      return header
    }

    static var headerOffline: HeaderState {
      var header = headerHome
      header.name = "Old MacBook Air"
      header.status = "Offline"
      header.dot = nil
      return header
    }
  }
#endif
