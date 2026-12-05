import EchoUI
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct ViewerWaitTests {
  private let display = DisplayInfo(
    id: 1,
    name: "Built-in Retina Display",
    pixelWidth: 3024,
    pixelHeight: 1964,
    pointWidth: 1512,
    pointHeight: 982
  )

  private func watching(_ notice: Notice? = nil, drawn: Bool = true) -> Watching {
    var watching = Watching(name: "work")
    watching.display = display
    watching.pictureShown = drawn
    if let notice {
      watching.note(notice)
    }
    return watching
  }

  @Test("connecting, reconnecting and a silent Mac are waits with their patience; a picture, a code or an end is not")
  func waits() {
    #expect(ViewerWait(.connecting) == .connecting)
    #expect(ViewerWait(.connected(watching(drawn: false))) == .connecting)
    #expect(ViewerWait(.reconnecting(watching())) == .reconnecting)
    var silent = watching()
    silent.silent = true
    #expect(ViewerWait(.connected(silent)) == .silent)
    #expect(ViewerWait.connecting.patience == Motion.stillConnecting)
    #expect(ViewerWait.reconnecting.patience == Motion.stillReconnecting)
    #expect(ViewerWait.silent.patience == Motion.stillReconnecting)
    #expect(ViewerWait(.connected(watching())) == nil)
    #expect(ViewerWait(.connected(watching(.locked))) == nil)
    #expect(ViewerWait(.connected(watching(.screenRecordingOff, drawn: false))) == nil)
    #expect(ViewerWait(.waiting(SampleCode.code, matched: false)) == nil)
    #expect(ViewerWait(.ended(.stopped)) == nil)
    var quitting = watching(.screenRecordingOff, drawn: false)
    quitting.note(.ended)
    #expect(ViewerWait(.reconnecting(quitting)) == nil)
  }

  @Test("a reconnect that got in but hasn't drawn is still the same wait")
  func reconnectThatGotIn() {
    let paused = watching()
    let shown = ViewerPresenter.shown(.connected(watching(drawn: false)), paused: paused)
    #expect(ViewerWait(shown) == .reconnecting)
  }
}
