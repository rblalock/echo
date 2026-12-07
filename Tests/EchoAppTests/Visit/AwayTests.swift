import Testing

@testable import EchoApp

struct AwayTests {
  @Test("this Mac is away from its screen locking, sleeping or switching user until that ends")
  func eachReason() {
    for reason in [Away.Reason.locked, .asleep, .otherUser] {
      var away = Away()
      #expect(!away.isAway)
      away.note(reason, holds: true)
      #expect(away.isAway)
      away.note(reason, holds: false)
      #expect(!away.isAway)
    }
  }

  @Test("waking while still locked stays away, until the unlock")
  func wakeWhileLocked() {
    var away = Away()
    away.note(.locked, holds: true)
    away.note(.asleep, holds: true)
    away.note(.asleep, holds: false)
    #expect(away.isAway)
    away.note(.locked, holds: false)
    #expect(!away.isAway)
  }

  @Test("an end without its start, such as a wake with no sleep seen, leaves this Mac as it was")
  func endWithoutStart() {
    var away = Away()
    away.note(.asleep, holds: false)
    #expect(!away.isAway)
    away.note(.locked, holds: true)
    away.note(.otherUser, holds: false)
    #expect(away.isAway)
  }

  @Test("this Mac starts away while its screen is locked or another account is in front")
  func startsAway() {
    #expect(Away.at(locked: true, onConsole: true).isAway)
    #expect(Away.at(locked: false, onConsole: false).isAway)
    #expect(!Away.at(locked: false, onConsole: true).isAway)
  }
}
