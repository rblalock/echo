import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SettingsPresenterTests {
  private let preferences = PreferenceValues(newMacsControl: true, showStats: false, systemShortcuts: true, asked: [])

  private func state(
    problem: String? = nil,
    accessibility: Bool = false,
    openAtLoginFailed: Bool = false
  ) -> SettingsState {
    SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: [],
      others: [],
      preferences: preferences,
      permissions: [.accessibility: accessibility],
      openAtLogin: false,
      openAtLoginFailed: openAtLoginFailed,
      problem: problem,
      reopening: false,
      version: ("1", "1")
    )
  }

  @Test("a permission is On, then Allow… until asked once, then Open Settings, and Reopen too for Screen Recording")
  func permissionRows() {
    #expect(SettingsPresenter.row(.accessibility, on: true, asked: true).isOn)
    #expect(SettingsPresenter.row(.accessibility, on: false, asked: false).status == .allow(SettingsWords.allow))
    let asked = SettingsPresenter.row(.accessibility, on: false, asked: true)
    #expect(asked.status == .openSettings(SettingsWords.openSettings))
    #expect(asked.detail == SettingsWords.turnedDown)
    let recording = SettingsPresenter.row(.screenRecording, on: false, asked: true)
    #expect(recording.status == .reopen(SettingsWords.reopen, settings: SettingsWords.openSettings))
    let reopening = SettingsPresenter.row(.screenRecording, on: false, asked: true, reopening: true)
    #expect(reopening.status == .reopening(SettingsWords.reopening))
  }

  @Test("Screen Recording turned down says to reopen Echo once it is on; Accessibility only says it was turned down")
  func turnedDown() {
    #expect(SettingsPresenter.row(.screenRecording, on: false, asked: true).detail == SettingsWords.turnedDownReopen)
    #expect(SettingsPresenter.row(.accessibility, on: false, asked: true).detail == SettingsWords.turnedDown)
  }

  @Test("what went wrong replaces what sharing means, under the share switch")
  func problem() {
    #expect(state().share.detail == SettingsWords.shareDetail)
    #expect(state(problem: "Couldn't share").share.detail == "Couldn't share")
  }

  @Test("Open at Login says when macOS didn't take the change")
  func openAtLoginFailed() {
    #expect(state().openAtLogin.detail == SettingsWords.openAtLoginDetail)
    #expect(state(openAtLoginFailed: true).openAtLogin.detail == SettingsWords.openAtLoginFailed)
  }

  @Test("the keyboard's footnote says whether Accessibility here lets system shortcuts go")
  func keyboardFootnote() {
    #expect(state(accessibility: true).keyboardFootnote == SettingsWords.shortcutsOn)
    #expect(state(accessibility: false).keyboardFootnote == SettingsWords.shortcutsOff)
  }

  @Test("Macs that may open this one and Macs this one opens are listed apart, each with its own Forget")
  func remembered() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let macs = [
      PairedMac(name: "work", address: nil, key: key, mayConnectHere: true, mayControl: false),
      PairedMac(name: "studio", address: "studio", key: key, mayConnectHere: false),
    ]
    let state = SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: macs,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1.0", "1")
    )
    #expect(state.remembered.map(\.name) == ["work"])
    #expect(state.remembered.first?.detail == SettingsWords.canWatch)
    #expect(state.remembered.first?.forgetEvent == .forget(macs[0].rowID))
    #expect(state.opened.map(\.name) == ["studio"])
    #expect(state.opened.first?.forgetEvent == .forgetOpened(macs[1].rowID))
  }

  @Test("a Mac paired both ways is in both lists, under a different row identity in each")
  func bothWays() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let mac = PairedMac(name: "Home", address: "home.ts.net", key: key, mayConnectHere: true)
    let state = SettingsPresenter.state(
      sharing: true,
      name: "work",
      macs: [mac],
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1", "1")
    )
    #expect(state.remembered.first?.id != state.opened.first?.id)
    #expect(state.remembered.first?.forgetEvent == .forget(mac.rowID))
    #expect(state.opened.first?.forgetEvent == .forgetOpened(mac.rowID))
  }

  @Test("Other Macs lists the Macs found that are shared, in Settings' own words, beside the Macs allowed here")
  func others() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let allowed = PairedMac(name: "work", address: "work.local", key: key, mayConnectHere: true)
    let found = [
      ListedMac(
        id: "studio.tail1234.ts.net",
        name: "studio",
        address: "studio.tail1234.ts.net",
        online: true,
        sharing: true,
        otherKey: false
      )
    ]
    let state = SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: [allowed],
      others: found,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1", "1")
    )
    #expect(state.remembered.map(\.name) == ["work"])
    #expect(state.others.map(\.id) == ["studio.tail1234.ts.net"])
    #expect(state.others.map(\.detail) == [SettingsWords.otherSharing])
    #expect(state.others.map(\.symbol) == ["macstudio"])
  }
}
