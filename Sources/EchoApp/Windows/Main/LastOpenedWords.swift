import Foundation

/// When a Mac was last opened from this one, as its page says it: today at a time, yesterday, a day this week, or a
/// date; or that it never was.
enum LastOpenedWords {
  // The most days ago a day's name still says it, as within the week.
  private static let dayNamedWithin = 6

  /// The note.
  ///
  /// - Parameters:
  ///   - date: When it was last opened; nil if never.
  ///   - now: The time now.
  ///   - calendar: The calendar, its time zone and locale, the words are in.
  /// - Returns: The note.
  static func note(_ date: Date?, now: Date, calendar: Calendar) -> String {
    guard let date else {
      return MainWords.notOpened
    }
    let locale = calendar.locale ?? .current
    if calendar.isDate(date, inSameDayAs: now) {
      var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
      time.timeZone = calendar.timeZone
      return MainWords.openedToday(date.formatted(time))
    }
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now))
    if days.day == 1 {
      return MainWords.openedYesterday
    }
    let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    if let day = days.day, day > 1, day <= dayNamedWithin {
      return MainWords.openedOn(date.formatted(style.weekday(.wide)))
    }
    let dayAndMonth = style.day()
      .month(.abbreviated)
    return MainWords.openedOn(date.formatted(dayAndMonth))
  }
}
