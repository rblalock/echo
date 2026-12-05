import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct ViewerFetchesTests {
  private static let offered = FilesOffered(id: 1, purpose: .pastedFiles, items: 1, bytes: 1_200_000_000, name: "a.mov")

  private static func report(_ stage: FetchReport.Stage, picture: Bool = false) throws -> FetchReport {
    let offered = try #require(
      picture
        ? FilesOffered(id: 1, purpose: .pastedPicture, items: 1, bytes: 9, name: "Picture.png")
        : Self.offered
    )
    return FetchReport(offered, stage: stage)
  }

  private static func card(_ report: FetchReport, control: ControlLeave = .allowed) -> TransferState {
    ViewerPresenter.fetch(report, from: "work", control: control)
  }

  @Test("the card says getting, with a percent, then copied")
  func getting() throws {
    let going = Self.card(try Self.report(.getting(taken: 480_000_000, of: 1_200_000_000)))
    #expect(going.line == ViewerWords.gettingFrom("a.mov", items: 1, picture: false, from: "work"))
    #expect(going.percent == ViewerWords.percent(40))
    #expect(going.cancel == ViewerWords.cancelTransfer)
    #expect(going.mark == .going)
    let picture = Self.card(try Self.report(.getting(taken: 0, of: 9), picture: true))
    #expect(picture.line == ViewerWords.gettingFrom("Picture.png", items: 1, picture: true, from: "work"))
    let landed = FileLanding(outcome: .onClipboard, name: "a.mov")
    let done = Self.card(try Self.report(.ended(.landed(landed))))
    #expect(done.line == ViewerWords.copiedFrom("work"))
    #expect(done.mark == .done)
  }

  @Test("an offer over the limit shows its size and Bring, with Cancel to put it away")
  func asking() throws {
    let card = Self.card(try Self.report(.asking))
    #expect(card.line == ViewerWords.offeredSize("a.mov", items: 1, size: "1.2 GB", on: "work"))
    #expect(card.detail == ViewerWords.tooBigToBringAlong)
    #expect(card.action == ViewerWords.bring)
    #expect(card.cancel == ViewerWords.cancelTransfer)
  }

  @Test("each way a fetch can end has its sentence, the same only where the person does the same next")
  func endings() throws {
    let ends: [FileEnd] =
      [
        .landed(FileLanding(outcome: .onClipboard, name: "a.mov")),
        .landed(FileLanding(outcome: .shown, name: "a.mov")),
        .refused(.notAllowed), .refused(.locked), .refused(.noRoom), .refused(.gone),
        .failed(.cancelled), .failed(.couldntRead), .failed(.couldntWrite), .failed(.badEntry),
        .dropped, .notOpened,
      ]
    let lines = try ends.map { Self.card(try Self.report(.ended($0))).line }
    #expect(Set(lines).count == ends.count)
    // No folder could be made here, or nothing written: both are this Mac failing to save.
    let noFolder = Self.card(try Self.report(.ended(.refused(.cantUseFolder))))
    #expect(noFolder.line == Self.card(try Self.report(.ended(.failed(.couldntWrite)))).line)
    #expect(Self.card(try Self.report(.tooBig, picture: true)).line == ViewerWords.pictureTooBigToBring)
    let leftOff = Self.card(try Self.report(.leftOffClipboard, picture: true))
    #expect(leftOff.line == ViewerWords.copiedHereMeanwhile("Picture.png"))
    let needsAccessibility = Self.card(try Self.report(.ended(.refused(.notAllowed))), control: .needsAccessibility)
    #expect(needsAccessibility.line == ViewerWords.needsAccessibility("work"))
  }

  @Test("the one card shows whichever of a transfer and a fetch began last")
  func oneCard() throws {
    var watching = Watching(name: "work")
    watching.display = DisplayInfo(id: 1, name: "", pixelWidth: 1, pixelHeight: 1, pointWidth: 1, pointHeight: 1)
    watching.pictureShown = true
    let chrome = ViewerPresenter.chrome(
      name: "work",
      thisMac: "home",
      phase: .connected(watching),
      mode: .controlling,
      scale: .fit,
      showsStats: false,
      connectingShown: true,
      reconnectingShown: false,
      stillWaiting: false,
      passingNote: nil,
      pairAgainFailed: nil,
      shortcut: .standard
    )
    let transfer = TransferReport(name: "b.txt", count: 1, stage: .reading)
    let fetch = try Self.report(.asking)
    func shown(fetchFirst: Bool) -> String? {
      ViewerPresenter.files(
        chrome,
        dragging: false,
        getting: nil,
        transfer: transfer,
        fetch: fetch,
        fetchFirst: fetchFirst,
        control: .allowed
      )
      .transfer?
      .line
    }
    #expect(shown(fetchFirst: true) == Self.card(fetch).line)
    #expect(shown(fetchFirst: false) == ViewerWords.sending("b.txt", count: 1, to: "work"))
    // With no transfer shown, the fetch shows whichever began last; with no fetch, never.
    #expect(ViewerPresenter.showsFetch(transfer: nil, fetch: fetch, fetchFirst: false))
    #expect(!ViewerPresenter.showsFetch(transfer: transfer, fetch: nil, fetchFirst: true))
  }
}
