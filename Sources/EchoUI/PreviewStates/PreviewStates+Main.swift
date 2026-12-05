#if DEBUG
  import SwiftUI

  extension PreviewStates {
    /// The window's first size, which the previews draw at.
    static let mainSize = MainLayout.firstSize
    /// A window too narrow for the sidebar beside the card, which shows over it.
    static let narrowSize = CGSize(width: 600, height: mainSize.height)
    /// The card's width beside the sidebar in the first window.
    static let cardWidth = mainSize.width - MainLayout.sidebarWidth
    /// A sidebar row's width.
    static let rowWidth = MainLayout.sidebarWidth - MainLayout.sidebarInset * 2
    /// The header's inset while the sidebar is hidden, clear of the window buttons and the toggle.
    static let headerBesideToggle = MainLayout.headerLeading(
      mode: .hidden,
      buttons: MainLayout.windowButtons,
      stageTakesScreen: false
    )

    /// A stand-in for the other Mac's picture.
    static let wallpaper = LinearGradient(
      colors: [Color(hex: 0x5B8CFF), Color(hex: 0x9B6BFF), Color(hex: 0xFF8FB1)],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )

    static let mainHome = MainState(
      sidebar: sidebarHome,
      header: headerHome,
      stage: .mac(sharingPage),
      isOnStage: false,
      layout: .window,
      isResizing: false,
      windowButtons: MainLayout.windowButtons,
      band: .zero,
      chromeShare: 1,
      pictureRoom: MainLayout.pictureRoom(window: mainSize, isFullScreen: false, band: .zero, chromeShare: 1),
      prompt: nil,
      hint: nil
    )

    static var mainOffline: MainState {
      var state = mainHome
      state.sidebar.selected = .mac("air")
      state.header = headerOffline
      state.stage = .mac(offlinePage)
      return state
    }

    static var mainNoMacs: MainState {
      var state = mainHome
      state.sidebar = sidebarNoMacs
      // As the presenter gives it: the card's own words say what to do.
      state.header = HeaderState(name: "", status: "", dot: nil, controls: nil, leave: nil, pulse: 0)
      state.stage = .empty(noMacsPage)
      return state
    }

    static var mainConnecting: MainState {
      var state = mainHome
      state.header = headerConnecting
      state.stage = .connecting(connecting)
      return state
    }

    static var mainChecking: MainState {
      var state = mainHome
      state.sidebar.selected = .mac("studio")
      state.header = headerChecking
      state.header.name = "Studio"
      state.stage = .message(compare)
      return state
    }

    static var mainOnStage: MainState {
      var state = mainHome
      state.sidebar = sidebarVisiting
      state.sidebar.mode = .hidden
      state.header = headerOnStage
      state.stage = .picture
      state.isOnStage = true
      state.hint = hint
      return state
    }

    static var mainOverCard: MainState {
      var state = mainOnStage
      state.sidebar.overlay = true
      state.hint = nil
      return state
    }

    static var mainLocked: MainState {
      var state = mainOnStage
      state.header.status = "Locked"
      state.header.dot = .waiting
      state.header.controls = nil
      state.stage = .message(locked)
      state.hint = nil
      return state
    }

    /// The code matched there, and Allow not yet clicked.
    static var mainWaitingForAllow: MainState {
      var state = mainChecking
      state.header.status = "Waiting for approval"
      state.header.leave = "Cancel"
      state.stage = .message(matched)
      return state
    }

    /// Echo reopening on the Mac shown, the picture away meanwhile.
    static var mainReopening: MainState {
      var state = mainLocked
      state.header.status = "Reconnecting"
      state.stage = .message(reopening)
      return state
    }

    /// The picture paused while the link comes back.
    static var mainReconnecting: MainState {
      var state = mainOnStage
      state.header.status = "Reconnecting"
      state.header.dot = .waiting
      state.hint = nil
      return state
    }

    /// The sidebar shown over the card in a window too narrow for it beside the card.
    static var mainNarrowOverCard: MainState {
      var state = mainHome
      state.sidebar.mode = .hidden
      state.sidebar.overlay = true
      return state
    }

    static var mainSwitching: MainState {
      var state = mainOnStage
      state.prompt = switchPrompt
      state.hint = nil
      return state
    }

    static var mainEnded: MainState {
      var state = mainHome
      state.sidebar.selected = .mac("studio")
      state.header.name = "Studio"
      state.header.status = "Ended"
      state.header.dot = .resting
      state.stage = .message(ended)
      return state
    }

    /// In full screen with the picture on the card, which takes the whole window; the header rides in the title bar.
    static var mainFullScreen: MainState {
      var state = mainOnStage
      state.layout = .picture
      state.pictureRoom = mainSize
      return state
    }

    /// In full screen with a message in the picture's place: the stage takes the screen, its header over it.
    static var mainFullScreenMessage: MainState {
      var state = mainLocked
      state.layout = .message
      state.pictureRoom = mainSize
      return state
    }

    /// In full screen with no visit: the window's layout at the screen's size.
    static var mainFullScreenHome: MainState {
      var state = mainHome
      state.layout = .screen
      state.pictureRoom = mainSize
      return state
    }

    static var mainHidden: MainState {
      var state = mainHome
      state.sidebar.mode = .hidden
      return state
    }

    static let mains = [
      PreviewSample(name: "A Mac's page", state: mainHome),
      PreviewSample(name: "Offline", state: mainOffline),
      PreviewSample(name: "No Macs yet", state: mainNoMacs),
      PreviewSample(name: "Sidebar hidden", state: mainHidden),
      PreviewSample(name: "Connecting", state: mainConnecting),
      PreviewSample(name: "Check the code", state: mainChecking),
      PreviewSample(name: "Waiting for Allow", state: mainWaitingForAllow),
      PreviewSample(name: "On the stage", state: mainOnStage),
      PreviewSample(name: "Full screen", state: mainFullScreen),
      PreviewSample(name: "Full screen, a message", state: mainFullScreenMessage),
      PreviewSample(name: "Full screen, no visit", state: mainFullScreenHome),
      PreviewSample(name: "The sidebar over the picture", state: mainOverCard),
      PreviewSample(name: "Locked there", state: mainLocked),
      PreviewSample(name: "Echo reopening there", state: mainReopening),
      PreviewSample(name: "Reconnecting", state: mainReconnecting),
      PreviewSample(name: "Leave for another Mac", state: mainSwitching),
      PreviewSample(name: "Ended", state: mainEnded),
    ]
  }
#endif
