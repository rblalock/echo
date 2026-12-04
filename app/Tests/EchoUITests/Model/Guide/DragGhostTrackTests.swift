import Testing

@testable import EchoUI

struct DragGhostTrackTests {
  @Test("the ghost appears on the icon, crosses to the list, lands smaller as it fades, then rests unseen")
  func oneLoop() {
    #expect(DragGhostTrack.at(0, reduceMotion: false) == DragGhostTrack(progress: 0, opacity: 0, scale: 1))
    #expect(DragGhostTrack.at(Motion.ghostAppear, reduceMotion: false).opacity == 1)
    let halfway = DragGhostTrack.at((Motion.ghostAppear + Motion.ghostTravel) / 2, reduceMotion: false)
    #expect(abs(halfway.progress - 0.5) < 0.001)
    let landed = DragGhostTrack.at(Motion.ghostLand, reduceMotion: false)
    #expect(landed.progress == 1)
    #expect(landed.opacity == 0)
    #expect(landed.scale < 1)
    #expect(DragGhostTrack.at(Motion.ghostCycle - 0.01, reduceMotion: false).opacity == 0)
    let again = DragGhostTrack.at(Motion.ghostCycle * 5 + 0.9, reduceMotion: false)
    #expect(abs(again.progress - DragGhostTrack.at(0.9, reduceMotion: false).progress) < 0.000_1)
  }

  @Test("under Reduce Motion it rests where it lands")
  func still() {
    for time in [0, 0.9, 1.8, 2.5] {
      #expect(DragGhostTrack.at(time, reduceMotion: true) == .landed)
    }
  }
}
