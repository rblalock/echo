import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct ViewerPresenterTests {
  private let display = DisplayInfo(
    id: 1,
    name: "Built-in Retina Display",
    pixelWidth: 3024,
    pixelHeight: 1964,
    pointWidth: 1512,
    pointHeight: 982
  )

  private func watching(_ notice: Notice? = nil, display: Bool = true, drawn: Bool = true) -> Watching {
    var watching = Watching(name: "work")
    watching.display = display ? self.display : nil
    watching.pictureShown = display && drawn
    if let notice {
      watching.note(notice)
    }
    return watching
  }

  private func chrome(
    _ phase: ViewerPhase,
    mode: ViewerMode = .watching,
    shown: Bool = true,
    note: String? = nil
  ) -> ViewerChromeState {
    ViewerPresenter.chrome(
      name: "work",
      phase: phase,
      mode: mode,
      scale: .fit,
      showsStats: false,
      connectingShown: shown,
      passingNote: note,
      fullScreen: false
    )
  }

  @Test("connecting shows nothing for its first moments, then says so, with Cancel")
  func connecting() {
    #expect(chrome(.connecting, shown: false).message?.title == "")
    let shown = chrome(.connecting)
    #expect(shown.message?.title == ViewerWords.connecting("work"))
    #expect(shown.trailing == ViewerWords.cancel)
    #expect(!shown.hasPicture)
  }

  @Test("waiting for approval shows the code, and They Match until the person here says so")
  func waiting() {
    let state = chrome(.waiting(SampleCode.code, matched: false))
    #expect(state.message?.code == "599397")
    #expect(state.message?.action?.event == .codesMatch)
    #expect(state.dot == .waiting)
    let matched = chrome(.waiting(SampleCode.code, matched: true))
    #expect(matched.message?.action == nil)
    #expect(matched.message?.body == ViewerWords.matchedBody)
  }

  @Test("a session the other Mac ended says so, with Close")
  func stopped() {
    let state = chrome(.ended(.stopped))
    #expect(state.message?.title == ViewerWords.stopped("work"))
    #expect(state.trailing == ViewerWords.close)
  }

  @Test("a picture opens watching; controlling turns the dot blue")
  func picture() {
    let watched = chrome(.connected(watching()))
    #expect(watched.hasPicture)
    #expect(watched.message == nil)
    #expect(watched.mode == .watching)
    #expect(watched.dot == .live)
    let controlling = chrome(.connected(watching()), mode: .controlling)
    #expect(controlling.mode == .controlling)
    #expect(controlling.dot == .acting)
    #expect(controlling.status == ViewerWords.controlling)
  }

  @Test("without Accessibility there, the picture shows, Control is greyed out and a note says why")
  func watchOnly() {
    let state = chrome(.connected(watching(.accessibilityOff)), mode: .controlling)
    #expect(state.hasPicture)
    #expect(!state.canControl)
    #expect(state.mode == .watching)
    #expect(state.note == ViewerWords.needsAccessibility("work"))
    #expect(chrome(.connected(watching(.controlBack))).canControl)
  }

  @Test("Watch and Control name the shortcut that switches only while control can be taken")
  func modeHelp() {
    let controllable = chrome(.connected(watching(.controlBack)))
    #expect(controllable.watchHelp == ViewerWords.modeHelp(ViewerWords.watch))
    #expect(controllable.controlHelp == ViewerWords.modeHelp(ViewerWords.control))
    let watchOnly = chrome(.connected(watching(.watchOnly)))
    #expect(watchOnly.watchHelp == ViewerWords.watch)
    #expect(watchOnly.controlHelp == ViewerWords.control)
  }

  @Test("a lock over a watch-only Mac keeps it watch only once unlocked")
  func lockedWatchOnly() {
    var watching = watching(.watchOnly)
    watching.note(.locked)
    watching.note(.unlocked)
    let state = chrome(.connected(watching), mode: .controlling)
    #expect(!state.canControl)
    #expect(state.mode == .watching)
  }

  @Test("a locked Mac, or one without Screen Recording, fills the window with what to do")
  func noPicture() {
    #expect(chrome(.connected(watching(.locked))).message?.title == ViewerWords.locked("work"))
    #expect(chrome(.connected(watching(.screenRecordingOff))).message?.title == ViewerWords.noPicture("work"))
    #expect(!chrome(.connected(watching(.locked))).hasPicture)
    #expect(chrome(.connected(watching(.screenRecordingOff))).message?.action == nil)
  }

  @Test("a picture that stopped for any other reason says so, not Screen Recording, and offers to try again")
  func pictureStopped() {
    let message = chrome(.connected(watching(.pictureFailed))).message
    #expect(message?.title == ViewerWords.pictureStopped("work"))
    #expect(message?.action?.event == .retryPicture)
  }

  @Test("a picture this Mac couldn't decode says so, here, and offers to try again; trying shows it coming")
  func cantDecode() {
    var failed = watching()
    failed.couldntDecode()
    let message = chrome(.connected(failed)).message
    #expect(message?.title == ViewerWords.cantDecode("work"))
    #expect(message?.action?.event == .retryPicture)
    failed.retry()
    #expect(chrome(.connected(failed)).message?.title == ViewerWords.connecting("work"))
    #expect(!chrome(.connected(failed)).hasPicture)
  }

  @Test("reconnecting keeps the paused picture, watching only, with the chip")
  func reconnecting() {
    let state = chrome(.reconnecting(watching()), mode: .controlling)
    #expect(state.hasPicture)
    #expect(state.mode == .watching)
    #expect(!state.canControl)
    #expect(state.reconnecting == ViewerWords.reconnecting)
  }

  @Test("control comes back only to a picture that paused while controlling a Mac that allows it, and shows so")
  func controlReturns() {
    let returning = chrome(.reconnecting(watching()), mode: .controlling)
    #expect(returning.controlReturns)
    #expect(returning.chosen == .controlling)
    #expect(returning.mode == .watching)
    #expect(!chrome(.reconnecting(watching()), mode: .watching).controlReturns)
    #expect(!chrome(.reconnecting(watching(.watchOnly)), mode: .controlling).controlReturns)
    #expect(!chrome(.reconnecting(watching(drawn: false)), mode: .controlling).controlReturns)
    var silent = watching()
    silent.silent = true
    #expect(chrome(.connected(silent), mode: .controlling).controlReturns)
    #expect(!chrome(.connected(silent), mode: .watching).controlReturns)
    let live = chrome(.connected(watching()), mode: .controlling)
    #expect(!live.controlReturns)
    #expect(live.chosen == .controlling)
  }

  @Test("an ending reads Close; a no offers to ask again")
  func endings() {
    let unreachable = chrome(.ended(.cantReach))
    #expect(unreachable.trailing == ViewerWords.close)
    #expect(unreachable.message?.title == ViewerWords.cantReach("work"))
    #expect(chrome(.ended(.notApproved)).message?.action?.title == ViewerWords.askAgain)
  }

  @Test("the stats card has the delay, frames, picture, data, round trip, each stage, quality and late frames")
  func stats() {
    var watched = watching()
    watched.stream = StreamStarted(generation: 1, display: 1, width: 1512, height: 982)
    let lines = ViewerPresenter.stats(watched)
    let labels = lines.map(\.label)
    let first = [ViewerWords.delay, ViewerWords.frames, ViewerWords.picture, ViewerWords.data, ViewerWords.roundTrip]
    #expect(Array(labels.prefix(5)) == first)
    #expect(lines.count == 11)
    #expect(lines[0].value == ViewerWords.none)
    #expect(lines[2].value == "1512 × 982")
  }

  @Test("in full screen the button says it leaves full screen, with the symbol that does")
  func fullScreen() {
    let windowed = ViewerPresenter.chrome(
      name: "work",
      phase: .connecting,
      mode: .watching,
      scale: .fit,
      showsStats: false,
      connectingShown: false,
      passingNote: nil,
      fullScreen: false
    )
    let full = ViewerPresenter.chrome(
      name: "work",
      phase: .connecting,
      mode: .watching,
      scale: .fit,
      showsStats: false,
      connectingShown: false,
      passingNote: nil,
      fullScreen: true
    )
    #expect(windowed.fullScreen == ViewerWords.fullScreen)
    #expect(full.fullScreen == ViewerWords.exitFullScreen)
    #expect(full.fullScreenSymbol != windowed.fullScreenSymbol)
  }

  @Test("until the first frame is drawn the stage stays blank, or says Connecting once connecting has taken a moment")
  func heldUntilDrawn() {
    let quick = chrome(.connected(watching(drawn: false)), shown: false)
    #expect(!quick.hasPicture)
    #expect(quick.message == .blank)
    let slow = chrome(.connected(watching(drawn: false)), shown: true)
    #expect(!slow.hasPicture)
    #expect(slow.message?.title == ViewerWords.connecting("work"))
    #expect(chrome(.connected(watching())).hasPicture)
  }

  @Test("until a reconnect draws, the paused picture shows under Reconnecting, unless the new picture can't come")
  func shownWhileReconnecting() {
    let paused = watching()
    let fresh = watching(drawn: false)
    #expect(ViewerPresenter.shown(.connected(fresh), paused: paused) == .reconnecting(paused))
    #expect(ViewerPresenter.shown(.connected(fresh), paused: nil) == .connected(fresh))
    #expect(ViewerPresenter.shown(.connected(watching()), paused: paused) == .connected(watching()))
    var broken = fresh
    broken.couldntDecode()
    #expect(ViewerPresenter.shown(.connected(broken), paused: paused) == .connected(broken))
    let stopped = watching(.pictureFailed, drawn: false)
    #expect(ViewerPresenter.shown(.connected(stopped), paused: paused) == .connected(stopped))
  }

  @Test("a Mac that stops answering pauses the picture with a word, and nothing typed is sent until it answers")
  func silent() {
    var watching = Watching(name: "work")
    watching.silent = true
    let state = chrome(.connected(watching), mode: .controlling)
    #expect(state.reconnecting == ViewerWords.notAnswering("work"))
    #expect(state.mode == .watching)
    #expect(!state.canControl)
  }

  @Test("a declined Mac is not approved; a lost pairing is its own ending, with no Ask again; the rest can't reach it")
  func ending() {
    #expect(ViewerEnding(.forgotten("work")) == .lostPairing)
    #expect(chrome(.ended(.lostPairing)).message?.action == nil)
    #expect(ViewerEnding(.declined("work")) == .notApproved)
    #expect(ViewerEnding(.refused("work")) == .notApproved)
    #expect(ViewerEnding(.otherVersion(newer: true)) == .otherVersion(newer: true))
    #expect(ViewerEnding(.otherVersion(newer: false)) == .otherVersion(newer: false))
    #expect(ViewerEnding(.unreachable("work")) == .cantReach)
    #expect(ViewerEnding(.closed) == .cantReach)
  }

  @Test("a Mac on another version says which of the two Macs to update")
  func otherVersion() {
    let newer = chrome(.ended(.otherVersion(newer: true))).message
    #expect(newer?.title == ViewerWords.newerVersion("work"))
    #expect(newer?.body == ViewerWords.updateThisMac("work"))
    #expect(newer?.action == nil)
    let older = chrome(.ended(.otherVersion(newer: false))).message
    #expect(older?.title == ViewerWords.olderVersion("work"))
    #expect(older?.body == ViewerWords.updateOtherMac("work"))
    #expect(older?.action == nil)
  }

  @Test("the display menu shows only for a Mac with more than one display, with the shown one picked")
  func displayMenu() throws {
    var one = watching()
    one.displays = [display]
    #expect(chrome(.connected(one)).displays.isEmpty)
    let studio = DisplayInfo(
      id: 2,
      name: "Studio",
      pixelWidth: 5120,
      pixelHeight: 2880,
      pointWidth: 2560,
      pointHeight: 1440
    )
    var two = watching()
    two.displays = [display, studio]
    two.display = studio
    let state = chrome(.connected(two))
    #expect(state.displays == ["Built-in Retina Display", "Studio"])
    #expect(state.shownDisplayName == "Studio")
    var unnamed = two
    unnamed.displays[1].name = ""
    #expect(chrome(.connected(unnamed)).displays == ["Built-in Retina Display", ViewerWords.display(2)])
  }
}
