import AppKit
import EchoTestSupport
import EchoWire
import Testing

@testable import EchoApp
@testable import EchoLink

@MainActor
struct ViewerInputTests {
  private let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.theiskaa.echo.tests.\(UUID())"))

  @Test("a paste sends what was copied here before its ⌘V, and input that came meanwhile after it, in order")
  func paste() async throws {
    let recorder = Recorder<InputMessage>()
    let input = ViewerInput(clipboard: Clipboard(pasteboard) { .ask }) { recorder.record($0) }
    pasteboard.clearContents()
    pasteboard.setString("copied here", forType: .string)
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    let text = try #require(ClipboardText("copied here"))
    await eventually { recorder.all.count == 3 }
    #expect(recorder.all == [.clipboard(text), .key(paste), .key(up)])
    pasteboard.releaseGlobally()
  }

  @Test("arriving in the window sends a new copy only where macOS doesn't ask")
  func arrive() throws {
    let recorder = Recorder<InputMessage>()
    let asking = ViewerInput(clipboard: Clipboard(pasteboard) { .ask }) { recorder.record($0) }
    let allowed = ViewerInput(clipboard: Clipboard(pasteboard) { .alwaysAllow }) { recorder.record($0) }
    pasteboard.clearContents()
    pasteboard.setString("copied here", forType: .string)
    asking.arrive()
    #expect(recorder.all.isEmpty)
    allowed.arrive()
    #expect(recorder.all == [.clipboard(try #require(ClipboardText("copied here")))])
    pasteboard.releaseGlobally()
  }
}
