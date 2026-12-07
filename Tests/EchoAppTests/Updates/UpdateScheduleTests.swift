import Foundation
import Testing

@testable import EchoApp

struct UpdateScheduleTests {
  @Test("opening the window checks once a day, and at once if the clock went back past the last check")
  func onceADay() {
    let last = Date(timeIntervalSinceReferenceDate: 1_000_000)
    let day = TimeInterval(UpdateSchedule.checkEvery.components.seconds)
    #expect(UpdateSchedule.isDue(after: nil, at: last))
    #expect(!UpdateSchedule.isDue(after: last, at: last.addingTimeInterval(day - 1)))
    #expect(UpdateSchedule.isDue(after: last, at: last.addingTimeInterval(day)))
    #expect(UpdateSchedule.isDue(after: last, at: last.addingTimeInterval(-1)))
  }
}
