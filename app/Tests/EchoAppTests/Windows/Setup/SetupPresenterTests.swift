import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SetupPresenterTests {
  private let preferences = PreferenceValues(newMacsControl: true, showStats: false, systemShortcuts: true, asked: [])

  private func state(
    tailnet: [FoundMac] = [],
    tailscaleInstalled: Bool = true,
    problem: String? = nil
  ) -> SetupState {
    SetupPresenter.state(
      sharing: true,
      onTailnet: tailnet,
      onNetwork: [],
      tailscaleInstalled: tailscaleInstalled,
      preferences: preferences,
      permissions: [:],
      problem: problem,
      reopening: false
    )
  }

  @Test("Setup asks for Screen Recording only while sharing, and is ready once every permission it shows is on")
  func setup() {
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
      onTailnet: [FoundMac(name: "work", address: "work", online: true)],
      onNetwork: [FoundMac(name: "Studio", address: "studio.local", online: true)],
      tailscaleInstalled: true,
      preferences: preferences,
      permissions: [.accessibility: true]
    )
    #expect(!sharing.isReady)
    #expect(sharing.status == SetupWords.left([SettingsWords.screenRecording]))
    #expect(sharing.tailscale.detail == SetupWords.found(["work"]))
    #expect(sharing.network.detail == SetupWords.found(["Studio"]))
    #expect(viewing.network.on == nil)
  }

  @Test("without Tailscale, Setup says to install it rather than that no Mac was found")
  func noTailscale() {
    let missing = state(tailscaleInstalled: false)
    #expect(missing.tailscale.detail == SetupWords.noTailscale)
    #expect(missing.tailscale.on == nil)
    #expect(state().tailscale.detail == SetupWords.noneFound)
  }

  @Test("Macs the tailnet sees offline are left out of what Setup found")
  func offlineLeftOut() {
    let tailnet = [
      FoundMac(name: "work", address: "work", online: true),
      FoundMac(name: "studio", address: "studio", online: false),
    ]
    #expect(state(tailnet: tailnet).tailscale.detail == SetupWords.found(["work"]))
  }

  @Test("what went wrong replaces what sharing means, in the share row")
  func problem() {
    #expect(state().share.detail == SetupWords.shareDetail)
    #expect(state(problem: "Couldn't share").share.detail == "Couldn't share")
  }
}
