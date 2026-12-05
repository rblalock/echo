import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct GuidePresenterTests {
  private let tahoe = OperatingSystemVersion(majorVersion: 26, minorVersion: 2, patchVersion: 0)
  private let both: Set<Permission> = [.accessibility, .screenRecording]

  private func state(
    _ progress: GuideProgress,
    needed: Set<Permission>? = nil,
    states: [Permission: Bool] = [:],
    translocated: Bool = false,
    reopening: Bool = false
  ) -> GuideState {
    GuidePresenter.state(
      progress: progress,
      needed: needed ?? both,
      states: states,
      macOS: tahoe,
      translocated: translocated,
      reopening: reopening
    )
  }

  private func states(_ state: GuideState) -> [GuideStep.State] {
    state.steps.map(\.state)
  }

  @Test("Accessibility's guide lights the drag step and names the list")
  func accessibility() {
    let guide = state(GuideProgress(permission: .accessibility))
    #expect(guide.title == GuideWords.dragTitle)
    #expect(guide.wellCaption == GuideWords.wellCaption)
    #expect(guide.steps.map(\.text) == [GuideWords.stepDrag, GuideWords.stepSwitchAccessibility])
    #expect(guide.steps.first?.detail == GuideWords.orPlus)
    #expect(states(guide) == [.current, .later])
    #expect(guide.hint == GuideWords.alreadyOn)
    #expect(guide.status == .waiting(GuideWords.waiting))
    #expect(guide.reopen == nil)
    #expect(guide.showsGhost)
  }

  @Test("after the drop, the switch step is lit and the drag step ticked, and the ghost rests")
  func dropped() {
    let guide = state(GuideProgress(permission: .accessibility, dropped: true))
    #expect(states(guide) == [.done, .current])
    #expect(!guide.showsGhost)
  }

  @Test("Screen Recording's guide points at the top list and ends with Quit & Reopen, with Reopen once Echo landed")
  func screenRecording() {
    let start = state(GuideProgress(permission: .screenRecording))
    #expect(start.title == GuideWords.dragTitleTop)
    #expect(start.steps.map(\.text) == [GuideWords.stepDragTop, GuideWords.stepSwitch, GuideWords.stepQuitReopen])
    #expect(states(start) == [.current, .later, .later])
    #expect(start.reopen == nil)
    let dropped = state(GuideProgress(permission: .screenRecording, dropped: true))
    #expect(states(dropped) == [.done, .current, .current])
    #expect(dropped.reopen == SettingsWords.reopen)
    let reopening = state(GuideProgress(permission: .screenRecording, dropped: true), reopening: true)
    #expect(reopening.status == .reopening(SettingsWords.reopening))
    #expect(reopening.reopen == nil)
  }

  @Test("the label counts only what this place needs, and a single permission shows its name alone")
  func label() {
    #expect(
      state(GuideProgress(permission: .accessibility)).label == GuideWords.label(1, 2, SettingsWords.accessibility)
    )
    #expect(
      state(GuideProgress(permission: .screenRecording)).label == GuideWords.label(2, 2, SettingsWords.screenRecording)
    )
    let alone = state(GuideProgress(permission: .accessibility), needed: [.accessibility])
    #expect(alone.label == SettingsWords.accessibility)
  }

  @Test("a permission turned on says so, and All set once nothing is left")
  func on() {
    let accessibility = state(
      GuideProgress(permission: .accessibility, done: true),
      states: [.accessibility: true, .screenRecording: false]
    )
    #expect(accessibility.status == .on(GuideWords.isOn(SettingsWords.accessibility)))
    #expect(states(accessibility) == [.done, .done])
    #expect(!accessibility.showsGhost)
    let last = state(
      GuideProgress(permission: .screenRecording, done: true),
      states: [.accessibility: true, .screenRecording: true]
    )
    #expect(last.status == .on(GuideWords.allSet))
    #expect(last.reopen == nil)
  }

  @Test("an old entry turns the steps into remove with −, then drag in again, with no hint")
  func stale() {
    let accessibility = state(GuideProgress(permission: .accessibility, stale: true))
    #expect(accessibility.title == GuideWords.staleTitle)
    #expect(accessibility.line == GuideWords.staleLine)
    #expect(accessibility.steps.map(\.text) == [GuideWords.stepRemove, GuideWords.stepAddAgain])
    #expect(states(accessibility) == [.current, .later])
    #expect(accessibility.hint == nil)
    #expect(accessibility.showsGhost)
    let recording = state(GuideProgress(permission: .screenRecording, stale: true))
    #expect(recording.steps.map(\.text) == [GuideWords.stepRemove, GuideWords.stepAddAgain, GuideWords.stepQuitReopen])
    #expect(recording.reopen == SettingsWords.reopen)
  }

  @Test("Echo outside Applications is asked to move there first, with no steps or ghost")
  func translocated() {
    let guide = state(GuideProgress(permission: .accessibility), translocated: true)
    #expect(guide.moveFirst == GuideMove(text: GuideWords.moveFirst, action: SettingsWords.showInFinder))
    #expect(guide.title == nil)
    #expect(guide.wellCaption == nil)
    #expect(guide.steps.isEmpty)
    #expect(guide.hint == nil)
    #expect(!guide.showsGhost)
  }

  @Test("every step reads as one sentence to VoiceOver, with the other way to do it")
  func spoken() {
    let guide = state(GuideProgress(permission: .accessibility, dropped: true))
    #expect(
      guide.steps.map(\.accessibilityLabel) == [
        GuideWords.step(1, GuideWords.stepDone, GuideWords.stepDrag + " " + GuideWords.orPlus),
        GuideWords.step(2, GuideWords.stepNow, GuideWords.stepSwitchAccessibility + " " + GuideWords.password),
      ]
    )
  }
}
