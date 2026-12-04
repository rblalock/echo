import Foundation
import Testing

@testable import EchoApp

@MainActor
struct GuideMarkTests {
  private let written = Date(timeIntervalSinceReferenceDate: 1000)

  @Test("a guide cut short by reopening is picked up within ten minutes, not after")
  func resumes() {
    let mark = GuideMark(permission: .screenRecording, origin: .setup, dropped: true, at: written)
    #expect(mark.resumes(now: written.addingTimeInterval(5)))
    #expect(mark.resumes(now: written.addingTimeInterval(599)))
    #expect(!mark.resumes(now: written.addingTimeInterval(600)))
    #expect(!mark.resumes(now: written.addingTimeInterval(-60)))
  }

  @Test("Setup guides Screen Recording only while this Mac is shared, and Settings guides both")
  func needs() {
    #expect(GuideMark.Origin.setup.needs(sharing: false) == [.accessibility])
    #expect(GuideMark.Origin.setup.needs(sharing: true) == [.accessibility, .screenRecording])
    #expect(GuideMark.Origin.settings.needs(sharing: false) == [.accessibility, .screenRecording])
  }
}
