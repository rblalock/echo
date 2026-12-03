import EchoHost
import EchoLink
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct ApprovalPresenterTests {
  private let english = Locale(identifier: "en_US")

  @Test("the prompt shows who asks, the code, the choices and the time left as minutes and seconds")
  func prompt() {
    let request = PairingRequest(name: "work", code: SampleCode.code)
    let state = ApprovalPresenter.prompt(
      request,
      choice: PromptChoice(control: false, remember: true),
      left: .seconds(52),
      locale: english
    )
    #expect(state.title == ApprovalWords.title("work"))
    #expect(state.code == "599397")
    #expect(!state.controls)
    #expect(state.remembers)
    #expect(state.countdown == ApprovalWords.countdown("0:52"))
    let late = ApprovalPresenter.prompt(request, choice: PromptChoice(), left: .seconds(-3), locale: english)
    #expect(late.countdown == ApprovalWords.countdown("0:00"))
  }

  @Test("Allow doesn't count in a request's first 700 ms, nor for another request's code")
  func allowCounts() {
    #expect(!ApprovalPresenter.counts(code: "599397", shown: "599397", upFor: .milliseconds(699)))
    #expect(ApprovalPresenter.counts(code: "599397", shown: "599397", upFor: .milliseconds(700)))
    #expect(!ApprovalPresenter.counts(code: "599397", shown: "123456", upFor: .seconds(5)))
    #expect(!ApprovalPresenter.counts(code: "599397", shown: nil, upFor: .seconds(5)))
  }

  @Test("Allow lets a Mac in at once only when the person pressed it and made every choice themselves")
  func confirms() {
    #expect(!ApprovalPresenter.confirms(.person, choicesByPerson: true))
    #expect(ApprovalPresenter.confirms(.elsewhere, choicesByPerson: true))
    #expect(ApprovalPresenter.confirms(.person, choicesByPerson: false))
  }

  @Test("a confirmed Allow counts only while the same request asks, with the choices it was confirmed for")
  func confirmedCounts() {
    let asked = PromptChoice(control: false, remember: false)
    #expect(ApprovalPresenter.counts(code: "599397", asking: "599397", choice: asked, confirmedFor: asked))
    #expect(!ApprovalPresenter.counts(code: "599397", asking: nil, choice: asked, confirmedFor: asked))
    #expect(!ApprovalPresenter.counts(code: "599397", asking: "123456", choice: asked, confirmedFor: asked))
    let changed = PromptChoice(control: false, remember: true)
    #expect(!ApprovalPresenter.counts(code: "599397", asking: "599397", choice: changed, confirmedFor: asked))
  }

  @Test("macOS's confirmation names the Mac asking, cut like the prompt's")
  func confirmation() {
    let long = PairingRequest(name: String(repeating: "x", count: 255), code: SampleCode.code)
    #expect(ApprovalPresenter.confirmation(long) == ApprovalWords.confirm(String(repeating: "x", count: 40) + "…"))
  }

  @Test("a name the asking Mac chose is cut to what the prompt can show")
  func longName() {
    let long = String(repeating: "x", count: 255)
    let state = ApprovalPresenter.prompt(
      PairingRequest(name: long, code: SampleCode.code),
      choice: PromptChoice(),
      left: .seconds(60)
    )
    #expect(state.title == ApprovalWords.title(String(repeating: "x", count: 40) + "…"))
    #expect(ApprovalPresenter.shown("work") == "work")
  }
}
