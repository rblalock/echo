import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct DemonstrationBudgetTests {
  private let start = Date(timeIntervalSinceReferenceDate: 0)

  private func at(_ seconds: TimeInterval) -> Date {
    start.addingTimeInterval(seconds)
  }

  @Test("the ghost rests after three loops it was seen, and only at a loop's rest")
  func threeLoops() {
    var budget = DemonstrationBudget()
    budget.appear(at: start)
    let lastFlight = Motion.ghostCycle * Double(Motion.ghostLoops - 1) + Motion.ghostLand / 2
    let inFlight = budget.allows(at: at(lastFlight), loopStart: start)
    #expect(inFlight)
    let atRest = budget.allows(at: at(DemonstrationBudget.limit), loopStart: start)
    #expect(!atRest)
    #expect(budget.isSpent)
    budget.appear(at: at(DemonstrationBudget.limit + 1))
    let after = budget.allows(at: at(DemonstrationBudget.limit + 1), loopStart: start)
    #expect(!after)
  }

  @Test("time hidden while the person points at the icon doesn't count")
  func hidden() {
    var budget = DemonstrationBudget()
    budget.appear(at: start)
    budget.disappear(at: at(Motion.ghostCycle))
    let away = TimeInterval(100)
    let back = at(Motion.ghostCycle + away)
    budget.appear(at: back)
    // Past its landing, where a budget counting the time away would end.
    let resting = (Motion.ghostLand + Motion.ghostCycle) / 2
    let allowed = budget.allows(at: at(Motion.ghostCycle + away + resting), loopStart: back)
    #expect(allowed)
    #expect(!budget.isSpent)
  }
}
