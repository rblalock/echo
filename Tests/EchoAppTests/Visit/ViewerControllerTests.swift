import EchoHost
import EchoLink
import EchoTestSupport
import Foundation
import Security
import Testing

@testable import EchoApp

// One fixed domain, emptied after each test, one test at a time: macOS keeps a file for every domain ever named.
@MainActor
@Suite(.serialized)
final class ViewerControllerTests {
  private nonisolated static let suite = "echo-tests-viewer"

  deinit {
    UserDefaults(suiteName: Self.suite)?
      .removePersistentDomain(forName: Self.suite)
  }

  // A viewer whose every dial ends with `error` at once, so each visit ends without reaching anything.
  private func viewer(failing error: LinkError) throws -> ViewerController {
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
    let identity = try #require(Identity(privateKey: key, name: "home", counter: .unsaved()))
    let thisMac = ThisMac(
      name: "home",
      identity: identity,
      store: PairedMacsStore(keeping: .unsaved(), seal: identity.seal)
    )
    let preferences = Preferences(try #require(UserDefaults(suiteName: Self.suite)))
    return ViewerController(
      thisMac: thisMac,
      preferences: preferences,
      pane: PicturePane(preferences: preferences, leftOut: HiddenWindows()),
      dial: { _, _, _, _, _ async throws(LinkError) in throw error },
      present: {},
      download: {},
      onChange: {}
    )
  }

  @Test("a visit opened again after it ended sends on files and input of its own, not the closed ones it ended with")
  func openAgain() async throws {
    let controller = try viewer(failing: .unreachable("work"))
    controller.connect(to: "work", called: "work", expecting: nil)
    await eventually { controller.visiting == nil }
    let (files, input) = (controller.files, controller.input)
    controller.send(.again)
    #expect(controller.files !== files)
    #expect(controller.input !== input)
  }

  @Test("a visit paired again sends on files and input of its own, not the closed ones it ended with")
  func pairAgain() async throws {
    let controller = try viewer(failing: .otherKey("work"))
    controller.connect(to: "work", called: "work", expecting: nil)
    await eventually { controller.visiting == nil }
    let (files, input) = (controller.files, controller.input)
    controller.send(.pairAgain)
    await eventually { controller.files !== files }
    #expect(controller.files !== files)
    #expect(controller.input !== input)
  }
}
