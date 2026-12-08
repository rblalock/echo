import EchoUI
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct VisitStateTests {
  private let first = DisplayInfo(
    id: 1,
    name: "Built-in Retina Display",
    pixelWidth: 3024,
    pixelHeight: 1964,
    pointWidth: 1512,
    pointHeight: 982
  )
  private let second = DisplayInfo(
    id: 2,
    name: "Studio Display",
    pixelWidth: 5120,
    pixelHeight: 2880,
    pointWidth: 2560,
    pointHeight: 1440
  )

  private func watching(
    _ display: DisplayInfo? = nil,
    drawn: Bool = true,
    control: ControlLeave = .allowed
  ) -> Watching {
    var watching = Watching(name: "work")
    watching.displays = [first, second]
    watching.display = display
    watching.pictureShown = display != nil && drawn
    watching.control = control
    return watching
  }

  @Test("control given back while the picture is paused stays given back when it returns")
  func givenBackWhilePaused() {
    var state = VisitState()
    state.choose(.controlling)
    #expect(state.tookControl)
    state.paused = (Watching(name: "work"), state.mode)
    state.mode = .watching
    #expect(state.chosen == .controlling)
    state.choose(.watching)
    #expect(state.chosen == .watching)
    #expect(state.paused?.mode == .watching)
  }

  @Test("a copy made there is written here only from this visit or the one just left, and only if control was taken")
  func copiesOnlyAfterControl() {
    var state = VisitState()
    #expect(!state.writesCopy(current: true, justLeft: false))
    #expect(!state.writesCopy(current: false, justLeft: false))
    #expect(state.writesCopy(current: false, justLeft: true))
    state.choose(.controlling)
    state.choose(.watching)
    #expect(state.writesCopy(current: true, justLeft: false))
    #expect(!state.writesCopy(current: false, justLeft: false))
  }

  @Test("after a reconnect, the new session asks once for the display the person chose, as it starts on the first")
  func chosenDisplayAskedOnce() {
    var state = VisitState()
    _ = state.connected(watching(first))
    #expect(state.choose(display: 1) == DisplayAsk(display: second, newSession: false, actualSize: false))
    state.retry(from: watching(second))
    state.startSession()
    #expect(state.connected(watching(first)).ask == DisplayAsk(display: second, newSession: true, actualSize: false))
    #expect(state.connected(watching(first)).ask == nil)
  }

  @Test("a display chosen and then changed back is never asked for again as its late confirmation comes")
  func olderChoiceConfirmedLate() {
    var state = VisitState()
    _ = state.connected(watching(first))
    _ = state.choose(display: 1)
    _ = state.choose(display: 0)
    #expect(state.connected(watching(second)).ask == nil)
  }

  @Test("a chosen display gone from the Mac gives way to the one the session shows")
  func chosenDisplayGone() {
    var state = VisitState()
    _ = state.connected(watching(first))
    _ = state.choose(display: 1)
    var unplugged = watching(first)
    unplugged.displays = [first]
    state.retry(from: watching(second))
    state.startSession()
    #expect(state.connected(unplugged).ask == DisplayAsk(display: first, newSession: false, actualSize: false))
  }

  @Test("a new session asks for its size even when the window's is unchanged, and 100% is shown again")
  func newSessionAsksForItsSize() {
    var state = VisitState()
    state.scale = .actual
    _ = state.connected(watching(first))
    state.retry(from: watching(first))
    state.startSession()
    #expect(state.connected(watching()).ask == nil)
    #expect(state.connected(watching(first)).ask == DisplayAsk(display: first, newSession: true, actualSize: true))
  }

  @Test("a reconnect that drops again before drawing keeps the picture paused before it, with the mode the person had")
  func droppedAgainBeforeDrawing() {
    var state = VisitState()
    let shown = watching(first)
    _ = state.connected(shown)
    state.choose(.controlling)
    state.retry(from: shown)
    state.startSession()
    _ = state.connected(watching(first, drawn: false))
    state.retry(from: watching(first, drawn: false))
    #expect(state.phase == .reconnecting(shown))
    #expect(state.paused?.picture == shown)
    #expect(state.mode == .watching)
    #expect(state.chosen == .controlling)
  }

  @Test("control comes back once the new session draws its picture, and not to a Mac that no longer allows it")
  func controlComesBackWithThePicture() {
    var state = VisitState()
    _ = state.connected(watching(first))
    state.choose(.controlling)
    state.retry(from: watching(first))
    _ = state.connected(watching(first, drawn: false))
    #expect(state.mode == .watching)
    _ = state.connected(watching(first))
    #expect(state.mode == .controlling)
    #expect(state.paused == nil)
    state.retry(from: watching(first))
    _ = state.connected(watching(first, control: .watchOnly))
    #expect(state.mode == .watching)
    #expect(state.paused == nil)
  }

  @Test("again starts the same visit afresh: connecting at once, nothing paused, nothing still, no copy written")
  func again() {
    var state = VisitState()
    _ = state.connected(watching(first))
    state.choose(.controlling)
    state.retry(from: watching(first))
    state.stillWaiting = true
    state.pairAgainFailed = "It couldn't be saved."
    state.end(.cantReach(afterDrop: true))
    state.again()
    #expect(state.phase == .connecting)
    #expect(state.connectingShown)
    #expect(state.paused == nil)
    #expect(state.mode == .watching)
    #expect(!state.stillWaiting)
    #expect(state.pairAgainFailed == nil)
    #expect(!state.writesCopy(current: true, justLeft: false))
  }

  @Test("the picture keeps the card from its first frame through a reconnect, until the visit ends or starts again")
  func onStage() {
    var state = VisitState()
    _ = state.connected(watching(first, drawn: false))
    #expect(!state.onStage)
    _ = state.connected(watching(first))
    #expect(state.onStage)
    state.retry(from: watching(first))
    #expect(state.onStage)
    state.end(.stopped)
    #expect(!state.onStage)
    _ = state.connected(watching(first))
    state.again()
    #expect(!state.onStage)
  }

  @Test("files copied there that couldn't be read are said once, as the clipboard note is")
  func filesNote() {
    var state = VisitState()
    var unreadable = watching(first)
    _ = state.connected(unreadable)
    unreadable.note(.filesUnreadable)
    #expect(state.connected(unreadable).notes.files)
    #expect(!state.connected(unreadable).notes.files)
  }

  @Test("the menu bar says connecting over a paused picture only once the window says Reconnecting over it too")
  func opening() {
    var state = VisitState()
    #expect(state.isOpening)
    _ = state.connected(watching(first))
    #expect(!state.isOpening)
    var silent = watching(first)
    silent.silent = true
    _ = state.connected(silent)
    #expect(!state.isOpening)
    state.retry(from: silent)
    _ = state.connected(watching(first, drawn: false))
    #expect(!state.isOpening)
    state.reconnectingShown = true
    #expect(state.isOpening)
    _ = state.connected(watching(first))
    state.reconnectingShown = false
    #expect(!state.isOpening)
  }
}
