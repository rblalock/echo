import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SetupPresenterTests {
  private let preferences = PreferenceValues(
    newMacsControl: true,
    showStats: false,
    systemShortcuts: true,
    checksForUpdates: true,
    controlShortcut: .standard,
    asked: []
  )

  private let macOS = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)

  private func state(
    tailnet: [FoundMac] = [],
    tailscaleInstalled: Bool = true,
    problem: Problem? = nil
  ) -> SetupState {
    SetupPresenter.state(
      sharing: true,
      onTailnet: tailnet,
      onNetwork: [],
      tailscaleInstalled: tailscaleInstalled,
      preferences: preferences,
      permissions: [:],
      problem: problem,
      reopening: false,
      macOS: macOS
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
      permissions: [.accessibility: true],
      macOS: macOS
    )
    #expect(viewing.permissions.map(\.id) == [Permission.accessibility.rawValue])
    #expect(viewing.isReady)
    let sharing = SetupPresenter.state(
      sharing: true,
      onTailnet: [FoundMac(name: "work", address: "work", online: true)],
      onNetwork: [FoundMac(name: "Studio", address: "studio.local", online: true)],
      tailscaleInstalled: true,
      preferences: preferences,
      permissions: [.accessibility: true],
      macOS: macOS
    )
    #expect(!sharing.isReady)
    #expect(sharing.status == SetupWords.left([SettingsWords.screenRecording]))
    #expect(sharing.tailscale.detail == SetupWords.found(["work"]))
    #expect(sharing.network.detail == SetupWords.found(["Studio"]))
    #expect(viewing.network.on == nil)
  }

  @Test("without Tailscale, Setup offers to get it; with it and nothing online, to open it")
  func tailscale() {
    let missing = state(tailscaleInstalled: false).tailscale
    #expect(missing.detail == SetupWords.findsAnywhere)
    #expect(missing.action == RowAction(title: SetupWords.getTailscale, event: .getTailscale))
    #expect(missing.on == nil)
    let noneOnline = state().tailscale
    #expect(noneOnline.detail == SetupWords.noneOnline)
    #expect(noneOnline.action == RowAction(title: SetupWords.openTailscale, event: .openTailscale))
    #expect(noneOnline.on == nil)
    let found = state(tailnet: [FoundMac(name: "work", address: "work", online: true)]).tailscale
    #expect(found.action == nil)
    #expect(found.on == SettingsWords.on)
  }

  @Test("with no Mac sharing nearby, Setup says what makes one appear, with nothing to click here")
  func noneNearby() {
    let network = state().network
    #expect(network.detail == SetupWords.noneYet)
    #expect(network.action == nil)
    #expect(network.on == nil)
  }

  @Test("Macs the tailnet sees offline are left out of what Setup found")
  func offlineLeftOut() {
    let tailnet = [
      FoundMac(name: "work", address: "work", online: true),
      FoundMac(name: "studio", address: "studio", online: false),
    ]
    #expect(state(tailnet: tailnet).tailscale.detail == SetupWords.found(["work"]))
  }

  @Test("sharing that couldn't start is a warning row with Try Again, and the switch keeps what sharing means")
  func shareProblem() {
    #expect(state().shareProblem == nil)
    let cantListen = state(problem: .link(.cantListen))
    #expect(cantListen.share.detail == SetupWords.shareDetail)
    #expect(cantListen.shareProblem?.action == RowAction(title: SettingsWords.tryAgain, event: .share(true)))
  }
}
