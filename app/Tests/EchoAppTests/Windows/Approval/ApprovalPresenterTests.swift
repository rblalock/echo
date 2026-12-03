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
