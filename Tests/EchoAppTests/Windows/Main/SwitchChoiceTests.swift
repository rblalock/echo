import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct SwitchChoiceTests {
  private func visit(letIn: Bool, ended: Bool = false) -> VisitShown {
    VisitShown(
      address: "isswork",
      choiceID: "isswork",
      serial: 1,
      chrome: ViewerPresenter.chrome(
        macs: .plain("isswork", thisMac: "MacBook Pro"),
        phase: .connecting,
        mode: .watching,
        scale: .fit,
        showsStats: false,
        connectingShown: true,
        reconnectingShown: false,
        stillWaiting: false,
        passingNote: nil,
        pairAgainFailed: nil,
        shortcut: .standard
      ),
      letIn: letIn,
      ended: ended,
      onStage: letIn,
      pulse: 0
    )
  }

  @Test("picking another Mac asks only once this one let us in")
  func asks() {
    #expect(SwitchChoice.of(.mac(choiceID: "Studio"), isVisited: false, visit: visit(letIn: true)) == .ask)
  }

  @Test("picking another Mac cancels an attempt still connecting")
  func cancels() {
    #expect(SwitchChoice.of(.mac(choiceID: "Studio"), isVisited: false, visit: visit(letIn: false)) == .leaveAndChoose)
  }

  @Test("picking another Mac just selects it after a visit ended, or with none open")
  func selects() {
    #expect(
      SwitchChoice.of(.mac(choiceID: "Studio"), isVisited: false, visit: visit(letIn: true, ended: true)) == .choose
    )
    #expect(SwitchChoice.of(.mac(choiceID: "Studio"), isVisited: false, visit: nil) == .choose)
  }

  @Test("picking the Mac open does nothing, nor Add a Mac while a Mac let us in")
  func stays() {
    #expect(SwitchChoice.of(.mac(choiceID: "isswork"), isVisited: true, visit: visit(letIn: true)) == .stay)
    #expect(SwitchChoice.of(.add, isVisited: false, visit: visit(letIn: true)) == .stay)
  }
}
