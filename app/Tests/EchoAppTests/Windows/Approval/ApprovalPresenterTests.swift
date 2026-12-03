import EchoHost
import EchoLink
import Testing

@testable import EchoApp

@MainActor
struct ApprovalPresenterTests {
  @Test("the prompt shows who asks, the code, the choices and the time left as minutes and seconds")
  func prompt() {
    let request = PairingRequest(name: "isswork", code: SampleCode.code)
    let state = ApprovalPresenter.prompt(
      request,
      choice: PromptChoice(control: false, remember: true),
      left: .seconds(52)
    )
    #expect(state.title == ApprovalWords.title("isswork"))
    #expect(state.code == "599397")
    #expect(!state.controls)
    #expect(state.remembers)
    #expect(state.countdown == ApprovalWords.countdown("0:52"))
    let late = ApprovalPresenter.prompt(request, choice: PromptChoice(), left: .seconds(-3))
    #expect(late.countdown == ApprovalWords.countdown("0:00"))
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
    #expect(ApprovalPresenter.shown("isswork") == "isswork")
  }
}
