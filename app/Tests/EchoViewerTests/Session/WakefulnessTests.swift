import Foundation
import Testing

@testable import EchoViewer

struct WakefulnessTests {
  @Test("while the picture can be seen, this Mac and its display stay awake, as a person watching may not touch it")
  func seen() {
    let wakefulness = Wakefulness(pictureVisible: true)
    #expect(wakefulness.options == [.idleSystemSleepDisabled, .idleDisplaySleepDisabled])
  }

  @Test("a picture that can't be seen lets the display sleep but keeps this Mac awake, so the session lasts")
  func hidden() {
    var wakefulness = Wakefulness(pictureVisible: true)
    #expect(wakefulness.picture(visible: false) == .idleSystemSleepDisabled)
    #expect(wakefulness.options == .idleSystemSleepDisabled)
    #expect(Wakefulness(pictureVisible: false).options == .idleSystemSleepDisabled)
  }

  @Test("a picture seen again holds the display again, and a sight that changes nothing changes nothing")
  func seenAgain() {
    var wakefulness = Wakefulness(pictureVisible: false)
    #expect(wakefulness.picture(visible: false) == nil)
    #expect(wakefulness.picture(visible: true) == [.idleSystemSleepDisabled, .idleDisplaySleepDisabled])
    #expect(wakefulness.picture(visible: true) == nil)
  }
}
