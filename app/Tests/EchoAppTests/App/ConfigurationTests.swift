import Foundation
import Testing

@testable import EchoApp

@MainActor
struct ConfigurationTests {
  @Test("a copy run from where macOS moves a downloaded app is translocated, one in Applications isn't")
  func translocated() {
    let moved = URL(filePath: "/private/var/folders/x/AppTranslocation/1A2B/d/Echo.app", directoryHint: .isDirectory)
    let installed = URL(filePath: "/Applications/Echo.app", directoryHint: .isDirectory)
    #expect(Configuration.isTranslocated(moved))
    #expect(!Configuration.isTranslocated(installed))
  }
}
