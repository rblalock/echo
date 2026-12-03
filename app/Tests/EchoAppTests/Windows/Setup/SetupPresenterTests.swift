import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SetupPresenterTests {
  @Test("Setup asks for Screen Recording only while sharing, and is ready once every permission it shows is on")
  func setup() throws {
    let preferences = Preferences(try #require(UserDefaults(suiteName: "echo-tests-\(UUID())"))).values
    let viewing = SetupPresenter.state(
      sharing: false,
      onTailnet: [],
      onNetwork: [],
      tailscaleInstalled: true,
      preferences: preferences,
      permissions: [.accessibility: true]
    )
    #expect(viewing.permissions.map(\.id) == [Permission.accessibility.rawValue])
    #expect(viewing.isReady)
    let sharing = SetupPresenter.state(
      sharing: true,
      onTailnet: [FoundMac(name: "isswork", address: "isswork", online: true)],
      onNetwork: [FoundMac(name: "Studio", address: "studio.local", online: true)],
      tailscaleInstalled: true,
      preferences: preferences,
      permissions: [.accessibility: true]
    )
    #expect(!sharing.isReady)
    #expect(sharing.status == SetupWords.left([SettingsWords.screenRecording]))
    #expect(sharing.tailscale.detail == SetupWords.found(["isswork"]))
    #expect(sharing.network.detail == SetupWords.found(["Studio"]))
    #expect(viewing.network.on == nil)
  }
}
