import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SettingsPresenterTests {
  // Read only, never written: registered defaults aren't saved, so no domain is left behind.
  private func preferences() throws -> Preferences {
    Preferences(try #require(UserDefaults(suiteName: "echo-tests-\(UUID())")))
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

  @Test("Macs that may open this one and Macs this one opens are listed apart, each with its own Forget")
  func remembered() throws {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let macs = [
      PairedMac(name: "isswork", address: nil, key: key, mayConnectHere: true, mayControl: false),
      PairedMac(name: "studio", address: "studio", key: key, mayConnectHere: false),
    ]
    let state = SettingsPresenter.state(
      sharing: true,
      name: "issBook",
      macs: macs,
      preferences: try preferences().values,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1.0", "1")
    )
    #expect(state.remembered.map(\.name) == ["isswork"])
    #expect(state.remembered.first?.detail == SettingsWords.canWatch)
    #expect(state.remembered.first?.forgetEvent == .forget(macs[0].rowID))
    #expect(state.opened.map(\.name) == ["studio"])
    #expect(state.opened.first?.forgetEvent == .forgetOpened(macs[1].rowID))
  }

  @Test("a Mac paired both ways is in both lists, under a different row identity in each")
  func bothWays() throws {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let mac = PairedMac(name: "issBook", address: "issbook.ts.net", key: key, mayConnectHere: true)
    let state = SettingsPresenter.state(
      sharing: true,
      name: "isswork",
      macs: [mac],
      preferences: try preferences().values,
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
  func others() throws {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let allowed = PairedMac(name: "isswork", address: "isswork.local", key: key, mayConnectHere: true)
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
      name: "issBook",
      macs: [allowed],
      others: found,
      preferences: try preferences().values,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1", "1")
    )
    #expect(state.remembered.map(\.name) == ["isswork"])
    #expect(state.others.map(\.id) == ["studio.tail1234.ts.net"])
    #expect(state.others.map(\.detail) == [SettingsWords.otherSharing])
    #expect(state.others.map(\.symbol) == ["macstudio"])
  }
}
