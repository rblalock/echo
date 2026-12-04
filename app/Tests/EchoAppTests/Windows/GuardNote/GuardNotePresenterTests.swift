import CoreGraphics
import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct GuardNotePresenterTests {
  private let size = CGSize(width: 356, height: 60)
  private let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
  private let gap = ApprovalLayout.guardNoteGap

  @Test("the note names this Mac as other Macs see it")
  func words() {
    #expect(GuardNotePresenter.note(thisMac: "Studio").detail == GuardNoteWords.detail("Studio"))
  }

  @Test("clicking on shows the note again only once it has held")
  func debounce() {
    #expect(GuardNotePresenter.shows(since: nil))
    #expect(!GuardNotePresenter.shows(since: Motion.guardNoteHold - .milliseconds(1)))
    #expect(GuardNotePresenter.shows(since: Motion.guardNoteHold))
  }

  @Test("a click's place from Quartz is flipped to the screen's, from the main display's height")
  func flips() {
    #expect(GuardNotePresenter.screenPoint(CGPoint(x: 10, y: 100), mainHeight: 900) == CGPoint(x: 10, y: 800))
  }

  @Test("the note is centred on a window it fits inside")
  func centred() {
    let settings = CGRect(x: 360, y: 200, width: 720, height: 500)
    let frame = GuardNotePresenter.frame(size, near: settings, within: visible, clear: [])
    #expect(frame.midX == settings.midX)
    #expect(frame.midY == settings.midY)
  }

  @Test("the note goes below the prompt it can't fit in, never over Allow")
  func belowPrompt() {
    let prompt = CGRect(x: 560, y: 600, width: 320, height: 240)
    let frame = GuardNotePresenter.frame(size, near: prompt, within: visible, clear: [prompt])
    #expect(frame.maxY == prompt.minY - gap)
    #expect(!frame.intersects(prompt))
  }

  @Test("the note goes above a window with no room below, and stays on the screen")
  func above() {
    let low = CGRect(x: 1300, y: 10, width: 140, height: 40)
    let frame = GuardNotePresenter.frame(size, near: low, within: visible, clear: [])
    #expect(frame.minY == low.maxY + gap)
    #expect(visible.contains(frame))
  }

  @Test("the note keeps off the banner's Stop even when that leaves it far from the window")
  func clearOfBanner() {
    let banner = CGRect(x: 1072, y: 791, width: 356, height: 72)
    let tall = CGRect(x: 1100, y: 5, width: 300, height: 770)
    let frame = GuardNotePresenter.frame(size, near: tall, within: visible, clear: [banner])
    #expect(!frame.intersects(banner))
    #expect(frame.minY == visible.minY + gap)
    #expect(visible.contains(frame))
  }
}
