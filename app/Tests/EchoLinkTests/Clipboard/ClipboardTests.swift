import AppKit
import EchoWire
import Testing

@testable import EchoLink

@MainActor
final class ClipboardTests {
  private let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.theiskaa.echo.tests.\(UUID())"))

  // Each test runs on its own instance: the pasteboard goes with it, even when a check fails partway.
  isolated deinit {
    pasteboard.releaseGlobally()
  }

  private func clipboard(_ access: NSPasteboard.AccessBehavior = .alwaysAllow, skipsCurrent: Bool = true) -> Clipboard {
    Clipboard(pasteboard, skipsCurrent: skipsCurrent) { access }
  }

  private func copy(_ text: String, as type: NSPasteboard.PasteboardType? = nil) {
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    if let type {
      pasteboard.setData(Data(), forType: type)
    }
  }

  @Test("what was on the clipboard before is never sent; a later copy is sent once")
  func onlyNewCopies() throws {
    copy("before")
    let clipboard = clipboard()
    #expect(clipboard.copied(asking: false) == nil)
    copy("after")
    #expect(clipboard.copied(asking: false) == .text(try #require(ClipboardText("after"))))
    #expect(clipboard.copied(asking: false) == nil)
  }

  @Test("text the other Mac sent isn't sent back")
  func noEcho() throws {
    let clipboard = clipboard()
    clipboard.write(try #require(ClipboardText("from the other Mac")))
    #expect(pasteboard.string(forType: .string) == "from the other Mac")
    #expect(clipboard.copied(asking: false) == nil)
  }

  @Test("a copy marked concealed, such as a password, or too long for the wire stays on this Mac")
  func concealedOrTooLong() {
    let clipboard = clipboard()
    copy("hunter2", as: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    #expect(clipboard.copied(asking: false) == nil)
    copy(String(repeating: "a", count: ClipboardText.longest + 1))
    #expect(clipboard.copied(asking: false) == nil)
  }

  @Test("where macOS would ask, nothing is read unless the person is pasting, and the copy waits for that")
  func asking() throws {
    let clipboard = clipboard(.ask)
    copy("copied")
    #expect(clipboard.copied(asking: false) == .notAllowed)
    #expect(clipboard.copied(asking: true) == .text(try #require(ClipboardText("copied"))))
  }

  @Test("where the person said never, nothing is read, even when pasting")
  func denied() {
    let clipboard = clipboard(.alwaysDeny)
    copy("copied")
    #expect(clipboard.copied(asking: true) == nil)
  }

  @Test("on the viewer, what was copied before the Mac was opened goes with the first look")
  func viewerStart() throws {
    copy("copied before")
    let clipboard = clipboard(skipsCurrent: false)
    #expect(clipboard.copied(asking: false) == .text(try #require(ClipboardText("copied before"))))
  }

  @Test("a copy marked transient stays on this Mac")
  func transient() {
    let clipboard = clipboard()
    copy("one-time code", as: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
    #expect(clipboard.copied(asking: false) == nil)
  }

  @Test("a copy from another device is read only when the person pastes, as reading fetches it")
  func remote() throws {
    let clipboard = clipboard()
    copy("from the phone", as: NSPasteboard.PasteboardType("com.apple.is-remote-clipboard"))
    #expect(clipboard.copied(asking: false) == nil)
    #expect(clipboard.copied(asking: true) == .text(try #require(ClipboardText("from the phone"))))
  }
}
