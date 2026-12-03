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
      phase: phase,
      mode: mode,
      scale: .fit,
      showsStats: false,
      connectingShown: true,
      passingNote: nil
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
}
