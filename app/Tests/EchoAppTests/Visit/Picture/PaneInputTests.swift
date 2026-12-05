import AppKit
import EchoTestSupport
import EchoWire
import Testing

@testable import EchoApp
@testable import EchoLink

@MainActor
struct PaneInputTests {
  private let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.theiskaa.echo.tests.\(UUID())"))

  @Test("a key the tap caught goes nowhere while control doesn't reach the other Mac")
  func caughtNotControlling() throws {
    let defaults = try #require(UserDefaults(suiteName: "echo-tests-pane-input"))
    let recorder = Recorder<InputMessage>()
    let routing = PaneInput(picture: PictureView(), preferences: Preferences(defaults)) {}
    routing.begin(ViewerInput(clipboard: Clipboard(pasteboard) { .ask }) { recorder.record($0) })
    let key = try #require(Key(code: KeyCode.c, down: true, modifiers: .command))
    routing.caught(key, isPaste: false)
    routing.caught(key, isPaste: true)
    #expect(!routing.controlling)
    #expect(recorder.all.isEmpty)
  }
}
