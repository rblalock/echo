import Foundation
import Testing

@testable import EchoApp

@MainActor
struct LastOpenedWordsTests {
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    calendar.locale = Locale(identifier: "en_GB")
    return calendar
  }()

  // Friday 4 December 2026, 22:00 UTC.
  private let now = Date(timeIntervalSince1970: 1_796_421_600)

  private func note(hoursAgo: Double?) -> String {
    LastOpenedWords.note(hoursAgo.map { now.addingTimeInterval(-$0 * 3600) }, now: now, calendar: calendar)
  }

  @Test("a Mac opened today says the time, yesterday says so, this week says the day, and older says the date")
  func words() {
    #expect(note(hoursAgo: 1) == MainWords.openedToday("21:00"))
    #expect(note(hoursAgo: 24) == MainWords.openedYesterday)
    #expect(note(hoursAgo: 72) == MainWords.openedOn("Tuesday"))
    #expect(note(hoursAgo: 24 * 30) == MainWords.openedOn("4 Nov"))
  }
}
