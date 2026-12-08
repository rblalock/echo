import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct ViewerFilesTests {
  private let display = DisplayInfo(
    id: 1,
    name: "Built-in Retina Display",
    pixelWidth: 3024,
    pixelHeight: 1964,
    pointWidth: 1512,
    pointHeight: 982
  )

  private func chrome(_ mode: ViewerMode, control: Notice? = nil) -> ViewerChromeState {
    var watching = Watching(name: "work")
    watching.display = display
    watching.pictureShown = true
    if let control {
      watching.note(control)
    }
    return ViewerPresenter.chrome(
      macs: .plain("work", thisMac: "home iMac"),
      phase: .connected(watching),
      mode: mode,
      scale: .fit,
      showsStats: false,
      connectingShown: true,
      reconnectingShown: false,
      stillWaiting: false,
      passingNote: nil,
      pairAgainFailed: nil,
      shortcut: .standard
    )
  }

  private func dragged(_ chrome: ViewerChromeState, _ control: ControlLeave = .allowed) -> ViewerChromeState {
    ViewerPresenter.files(
      chrome,
      dragging: true,
      getting: nil,
      transfer: nil,
      fetch: nil,
      fetchFirst: false,
      control: control
    )
  }

  @Test("files dragged over a picture being controlled light its edge and say where they go")
  func dragOverControlling() {
    let shown = dragged(chrome(.controlling))
    #expect(ViewerPresenter.takesDrops(chrome(.controlling)))
    #expect(shown.dropping)
    #expect(shown.note == ViewerWords.dropHere("work"))
  }

  @Test("a drag while only watching isn't taken, and says to take control")
  func dragWhileWatching() {
    let shown = dragged(chrome(.watching))
    #expect(!ViewerPresenter.takesDrops(chrome(.watching)))
    #expect(!shown.dropping)
    #expect(shown.note == ViewerWords.takeControlToDrop)
  }

  @Test("a drag over a Mac that lets this one only watch isn't taken, and says why")
  func dragOverWatchOnly() {
    let watchOnly = chrome(.controlling, control: .watchOnly)
    #expect(!ViewerPresenter.takesDrops(watchOnly))
    #expect(dragged(watchOnly, .watchOnly).note == ViewerWords.watchOnly("work"))
  }

  @Test("the chip names one file, and counts several, with how far, room for a hundred percent, and what waits")
  func chipNames() {
    let one = TransferReport(name: "report.pdf", count: 1, stage: .sending(sent: 40, of: 100))
    let shown = ViewerPresenter.transfer(one, to: "work", control: .allowed)
    #expect(shown.line == ViewerWords.sending("report.pdf", count: 1, to: "work"))
    #expect(shown.percent == CornerCardWords.percent(40))
    #expect(shown.widestPercent == CornerCardWords.percent(100))
    #expect(shown.progress == 0.4)
    #expect(shown.cancel == ViewerWords.cancelTransfer)
    let many = TransferReport(name: "a", count: 12, stage: .sending(sent: 0, of: 9), waiting: 1)
    let several = ViewerPresenter.transfer(many, to: "work", control: .allowed)
    #expect(several.line == ViewerWords.sending("a", count: 12, to: "work"))
    #expect(several.detail == ViewerWords.moreAfter(1))
  }

  @Test("a transfer waiting for the connection says so, holds its bar where it stood, and may be cancelled")
  func waitingForConnection() {
    let waiting = TransferReport(name: "report.pdf", count: 1, stage: .paused(sent: 40, of: 100))
    let shown = ViewerPresenter.transfer(waiting, to: "work", control: .allowed)
    #expect(shown.line == ViewerWords.waitingForConnection)
    #expect(shown.progress == 0.4 && shown.percent == CornerCardWords.percent(40))
    #expect(shown.cancel == ViewerWords.cancelTransfer)
  }

  @Test("cancel shows only while cancelling still changes anything")
  func cancelOnlyWhileItCounts() {
    let handed = TransferReport(name: "a", count: 1, stage: .sending(sent: 9, of: 9))
    #expect(ViewerPresenter.transfer(handed, to: "work", control: .allowed).cancel == nil)
  }

  @Test("the end says what an app never handed over wasn't sent, beside links left out")
  func missedSaid() {
    let report = TransferReport(
      name: "a.jpg",
      count: 3,
      stage: .ended(.landed(FileLanding(outcome: .saved, name: "a.jpg"))),
      linksLeftOut: 3,
      missed: 1
    )
    let card = ViewerPresenter.transfer(report, to: "work", control: .allowed)
    #expect(card.detail == ViewerWords.missed(1) + " " + ViewerWords.linksLeftOut(3))
  }

  @Test("the end says dropped, saved in that folder, or shown in Finder with what to do, never Downloads")
  func endings() {
    func ended(_ outcome: FileOutcome, count: Int = 1, links: Int = 0) -> CornerCardState {
      let landing = FileLanding(outcome: outcome, name: "report 2.pdf")
      let report = TransferReport(
        name: "report.pdf",
        count: count,
        stage: .ended(.landed(landing)),
        linksLeftOut: links
      )
      return ViewerPresenter.transfer(report, to: "work", control: .allowed)
    }
    #expect(ended(.dropped).line == ViewerWords.dropped("report 2.pdf", count: 1, on: "work"))
    #expect(ended(.dropped).mark == .done)
    #expect(ended(.saved, links: 3).line == ViewerWords.saved("report 2.pdf", count: 1, on: "work"))
    #expect(ended(.saved, links: 3).detail == ViewerWords.linksLeftOut(3))
    #expect(ended(.shown, count: 2).line == ViewerWords.shown(on: "work"))
    #expect(ended(.shown, count: 2).detail == ViewerWords.keepShown("report 2.pdf", count: 2))
    #expect(ended(.shown).mark == .problem)
    let saved = ended(.saved).line
    #expect(!saved.contains("Downloads"))
  }

  @Test("an end that isn't a landing says why, in the other Mac's words where it refused")
  func whyNot() {
    func ended(_ end: FileEnd, bytes: UInt64 = 0) -> String {
      var report = TransferReport(name: "report.pdf", count: 1, stage: .ended(end))
      report.bytes = bytes
      return ViewerPresenter.transfer(report, to: "work", control: .allowed).line
    }
    #expect(ended(.failed(.cancelled)) == ViewerWords.cancelled("work"))
    #expect(ended(.refused(.locked)) == ViewerWords.lockedThere("work"))
    #expect(ended(.refused(.noRoom), bytes: 12_000_000_000) == ViewerWords.noRoom("work", for: "12 GB"))
    #expect(ended(.dropped) == ViewerWords.linkDropped("report.pdf"))
    #expect(ended(.failed(.couldntRead)) == ViewerWords.couldntRead("report.pdf"))
    #expect(ended(.refused(.tooManyItems)) == ViewerWords.tooMany)
  }

  @Test("a transfer's chip shows only with the picture, never over a message")
  func onlyWithPicture() {
    var locked = chrome(.controlling, control: .locked)
    let report = TransferReport(name: "a", count: 1, stage: .reading)
    locked = ViewerPresenter.files(
      locked,
      dragging: false,
      getting: nil,
      transfer: report,
      fetch: nil,
      fetchFirst: false,
      control: .allowed
    )
    #expect(locked.transfer == nil)
    let shown = ViewerPresenter.files(
      chrome(.controlling),
      dragging: false,
      getting: "IMG.heic",
      transfer: nil,
      fetch: nil,
      fetchFirst: false,
      control: .allowed
    )
    #expect(shown.transfer?.line == ViewerWords.getting("IMG.heic"))
  }

  @Test("a paste shows nothing while its ⌘V waits, nor once pasted in time; late, it says to press ⌘V there")
  func pasteChip() {
    var hold = PasteHold()
    let landed = FileEnd.landed(FileLanding(outcome: .onClipboard, name: "Picture.png"))
    let going = TransferReport(name: "Picture.png", count: 1, stage: .reading, purpose: .pastedPicture, hold: hold)
    #expect(!ViewerPresenter.shows(going))
    var inTime = hold
    _ = inTime.ended(landed)
    #expect(!ViewerPresenter.shows(TransferReport(name: "a", count: 1, stage: .ended(landed), hold: inTime)))
    _ = hold.ranOut()
    #expect(ViewerPresenter.shows(TransferReport(name: "a", count: 1, stage: .reading, hold: hold)))
    let late = TransferReport(name: "a", count: 1, stage: .ended(landed), purpose: .pastedPicture, hold: hold)
    #expect(ViewerPresenter.shows(late))
    #expect(ViewerPresenter.transfer(late, to: "work", control: .allowed).line == ViewerWords.copiedThere("work"))
  }

  @Test("a paste that didn't land shows why at once; a picture too big for the clipboard there says so")
  func pasteMissed() {
    var hold = PasteHold()
    _ = hold.ended(.refused(.noRoom))
    let picture = TransferReport(
      name: "Picture.png",
      count: 1,
      stage: .ended(.refused(.noRoom)),
      purpose: .pastedPicture,
      hold: hold
    )
    #expect(ViewerPresenter.shows(picture))
    #expect(ViewerPresenter.transfer(picture, to: "work", control: .allowed).line == ViewerWords.pictureTooBig("work"))
  }
}
