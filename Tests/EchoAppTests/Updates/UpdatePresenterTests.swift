import Foundation
import Testing

@testable import EchoApp

@MainActor
struct UpdatePresenterTests {
  private let release = UpdateRelease.fixture()

  @Test("a download shows the whole percent it has reached, never rounding up")
  func downloading() throws {
    let card = try #require(UpdatePresenter.card(.downloading(release, 0.019)))
    #expect(card.percent == ViewerWords.percent(1))
    #expect(card.progress == 0.019)
  }

  @Test("Retry and Dismiss show only where they can work, and a failure shows its line whole")
  func failures() throws {
    for failure in [UpdateFailure.network, .inUse, .restore, .unfinished, .changed, .unstopped] {
      let card = try #require(UpdatePresenter.card(.failed(failure, release)))
      #expect((card.action != nil) == failure.canRetry)
      #expect((card.cancel != nil) == failure.canDismiss)
      #expect(card.lineLimit == nil)
    }
  }

  @Test("reopening can't be cancelled, and nothing shows while idle or checking quietly")
  func uncancellable() throws {
    let reopening = try #require(UpdatePresenter.card(.reopening))
    #expect(reopening.cancel == nil)
    #expect(UpdatePresenter.card(.idle) == nil)
    #expect(UpdatePresenter.card(.quietCheck) == nil)
  }
}
