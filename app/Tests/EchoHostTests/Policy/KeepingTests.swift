import Foundation
import Testing

@testable import EchoHost

struct KeepingTests {
  private static let now = Date(timeIntervalSince1970: 1_000_000_000)
  private static let day: TimeInterval = 24 * 60 * 60

  private static func kept(_ name: String, daysAgo: Double, bytes: UInt64 = 1) -> Keeping.Kept {
    Keeping.Kept(name: name, made: now.addingTimeInterval(-daysAgo * day), bytes: bytes)
  }

  @Test("a drop is kept for a week, then goes")
  func aWeek() {
    let kept = [Self.kept("new", daysAgo: 0), Self.kept("six", daysAgo: 6.9), Self.kept("old", daysAgo: 7.1)]
    #expect(Keeping.stale(kept, now: Self.now) == ["old"])
    #expect(Keeping.longest == 7 * Self.day)
  }

  @Test("past the most kept, the oldest go first and everything older with them, but never the newest drop")
  func oldestFirst() {
    let most = Keeping.most
    let kept = [
      Self.kept("oldest", daysAgo: 3, bytes: 1),
      Self.kept("older", daysAgo: 2, bytes: most / 2),
      Self.kept("newer", daysAgo: 1, bytes: most / 2),
      Self.kept("newest", daysAgo: 0, bytes: 1),
    ]
    #expect(Keeping.stale(kept, now: Self.now) == ["older", "oldest"])
    #expect(Keeping.stale([Self.kept("huge", daysAgo: 0, bytes: .max)], now: Self.now).isEmpty)
    let huge = [Self.kept("a", daysAgo: 0, bytes: .max), Self.kept("b", daysAgo: 1)]
    #expect(Keeping.stale(huge, now: Self.now) == ["b"])
  }
}
