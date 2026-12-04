import EchoUI
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct InputRouteTests {
  private let display = DisplayInfo(id: 1, name: "D", pixelWidth: 100, pixelHeight: 50, pointWidth: 50, pointHeight: 25)

  private func chrome(_ phase: ViewerPhase, mode: ViewerMode) -> ViewerChromeState {
    ViewerPresenter.chrome(
      name: "a",
      thisMac: "b",
      phase: phase,
      mode: mode,
      scale: .fit,
      showsStats: false,
      connectingShown: true,
      stillWaiting: false,
      passingNote: nil,
      pairAgainFailed: nil,
      fullScreen: false
    )
  }

  @Test("input goes to the other Mac only while controlling, with the window key and a live picture")
  func route() {
    var watching = Watching(name: "a")
    watching.display = display
    watching.pictureShown = true
    #expect(InputRoute.isControlling(isKey: true, chrome(.connected(watching), mode: .controlling)))
    #expect(!InputRoute.isControlling(isKey: false, chrome(.connected(watching), mode: .controlling)))
    #expect(!InputRoute.isControlling(isKey: true, chrome(.connected(watching), mode: .watching)))
    #expect(!InputRoute.isControlling(isKey: true, chrome(.reconnecting(watching), mode: .controlling)))
    watching.locked = true
    #expect(!InputRoute.isControlling(isKey: true, chrome(.connected(watching), mode: .controlling)))
  }

  private func shown(_ notice: Notice? = nil) -> Watching {
    var watching = Watching(name: "a")
    watching.display = display
    watching.pictureShown = true
    if let notice {
      watching.note(notice)
    }
    return watching
  }

  @Test("while watching a Mac that can be controlled, with the window in front, ⌘Esc alone is caught")
  func caughtWhileWatching() {
    let watching = chrome(.connected(shown()), mode: .watching)
    #expect(InputRoute.caught(isKey: true, watching, systemShortcuts: true) == .toggle)
  }

  @Test("a watch-only Mac, a window behind or no picture catches nothing")
  func caughtNothing() {
    let watchOnly = chrome(.connected(shown(.watchOnly)), mode: .watching)
    #expect(InputRoute.caught(isKey: true, watchOnly, systemShortcuts: true) == .nothing)
    let watching = chrome(.connected(shown()), mode: .watching)
    #expect(InputRoute.caught(isKey: false, watching, systemShortcuts: true) == .nothing)
    #expect(InputRoute.caught(isKey: true, chrome(.connecting, mode: .watching), systemShortcuts: true) == .nothing)
  }

  @Test("controlling catches every key only when system shortcuts go to the other Mac")
  func caughtWhileControlling() {
    let controlling = chrome(.connected(shown()), mode: .controlling)
    #expect(InputRoute.caught(isKey: true, controlling, systemShortcuts: true) == .everything)
    #expect(InputRoute.caught(isKey: true, controlling, systemShortcuts: false) == .toggle)
  }

  @Test("while a paused picture would bring control back, ⌘Esc alone is caught, so it can be given back")
  func caughtWhilePaused() {
    let returning = chrome(.reconnecting(shown()), mode: .controlling)
    #expect(InputRoute.caught(isKey: true, returning, systemShortcuts: true) == .toggle)
    #expect(!InputRoute.isControlling(isKey: true, returning))
    let watching = chrome(.reconnecting(shown()), mode: .watching)
    #expect(InputRoute.caught(isKey: true, watching, systemShortcuts: true) == .nothing)
  }
}
