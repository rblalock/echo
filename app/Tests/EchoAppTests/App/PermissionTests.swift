import Foundation
import Testing

@testable import EchoApp

@MainActor
struct PermissionTests {
  private let tahoe = OperatingSystemVersion(majorVersion: 26, minorVersion: 2, patchVersion: 0)
  private let next = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 1)

  @Test("each permission opens its own Privacy & Security list")
  func settingsURL() {
    let lists = Permission.allCases.map { $0.settingsURL?.absoluteString }
    #expect(
      lists == [
        "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
      ]
    )
  }

  @Test("each permission takes the name System Settings gives it on that macOS")
  func title() {
    #expect(Permission.screenRecording.title(on: tahoe) == SettingsWords.screenRecording)
    #expect(Permission.screenRecording.title(on: next) == SettingsWords.screenRecording)
    #expect(Permission.accessibility.title(on: tahoe) == SettingsWords.accessibility)
    #expect(Permission.accessibility.title(on: next) == SettingsWords.deviceControl)
  }

  @Test("Accessibility is guided before Screen Recording, which ends by reopening Echo")
  func guideOrder() {
    #expect(Permission.guideOrder == [.accessibility, .screenRecording])
    #expect(Set(Permission.guideOrder) == Set(Permission.allCases))
  }
}
