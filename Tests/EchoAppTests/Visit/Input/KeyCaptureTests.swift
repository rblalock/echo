import ApplicationServices
import CoreGraphics
import EchoLink
import EchoWire
import Testing

@testable import EchoApp

// On the main actor, as the tap is: it reads characters through AppKit.
@MainActor
struct KeyCaptureTests {
  private let controlC = ControlShortcut(keyCode: 8, character: "c", modifiers: [.control, .option])

  @Test("⌘Tab is caught and sent to the shared Mac, with exactly its modifier")
  func commandTab() throws {
    let event = try key(48, flags: .maskCommand)
    let key = try #require(Key(code: 48, down: true, modifiers: .command))
    #expect(decide(.keyDown, event, everything: true) == .send(key, isPaste: false))
  }

  @Test("⌘V is marked as the paste, so what was copied here goes ahead of it")
  func paste() throws {
    let event = try key(9, flags: .maskCommand)
    let key = try #require(Key(code: 9, down: true, modifiers: .command))
    #expect(decide(.keyDown, event, everything: true) == .send(key, isPaste: true))
    event.type = .keyUp
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    #expect(decide(.keyUp, event, everything: true) == .send(up, isPaste: false))
  }

  @Test("the control shortcut stays this Mac's, with Caps Lock on too; with another modifier or none it goes on")
  func takeBack() throws {
    #expect(decide(.keyDown, try key(53, flags: [.maskCommand, .maskAlphaShift]), everything: true) == .toggle)
    let escape = try #require(Key(code: 53, down: true, modifiers: []))
    #expect(decide(.keyDown, try key(53, flags: []), everything: true) == .send(escape, isPaste: false))
    #expect(decide(.keyDown, try key(53, flags: [.maskCommand, .maskAlternate]), everything: false) == .pass)
  }

  @Test("a chosen shortcut takes control, and ⌘Esc is then the other Mac's like any key")
  func chosenShortcut() throws {
    var held: UInt16?
    let pressed = try key(8, flags: [.maskControl, .maskAlternate])
    #expect(KeyCapture.decide(.keyDown, pressed, everything: true, shortcut: controlC, held: &held) == .toggle)
    let escape = try key(53, flags: .maskCommand)
    let sent = try #require(Key(code: 53, down: true, modifiers: .command))
    let decision = KeyCapture.decide(.keyDown, escape, everything: true, shortcut: controlC, held: &held)
    #expect(decision == .send(sent, isPaste: false))
  }

  @Test("a key Echo posted itself, as when this Mac views itself, is never caught again")
  func ownPost() throws {
    let event = try key(0, flags: [])
    event.setIntegerValueField(.eventSourceUserData, value: InputTag.value)
    #expect(decide(.keyDown, event, everything: true) == .pass)
  }

  @Test("a key meant for another app's panel goes to it")
  func otherApp() throws {
    let event = try key(0, flags: [])
    event.setIntegerValueField(.eventTargetUnixProcessID, value: 1)
    #expect(decide(.keyDown, event, everything: true) == .pass)
  }

  @Test("a modifier key going down is sent as itself, and a tap macOS turned off is turned back on")
  func modifierAndTimeout() throws {
    // Command, with the device-dependent bit of the left Command key.
    let event = try key(55, flags: CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x08))
    let key = try #require(Key(code: 55, down: true, modifiers: .command))
    #expect(decide(.flagsChanged, event, everything: true) == .send(key, isPaste: false))
    #expect(decide(.tapDisabledByTimeout, event, everything: true) == .resume)
  }

  @Test("the shortcut switches once as it goes down; its repeats and its key up are swallowed")
  func toggleOnce() throws {
    var held: UInt16?
    let event = try key(53, flags: .maskCommand)
    #expect(KeyCapture.decide(.keyDown, event, everything: false, shortcut: .standard, held: &held) == .toggle)
    event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
    #expect(KeyCapture.decide(.keyDown, event, everything: false, shortcut: .standard, held: &held) == .swallow)
    #expect(KeyCapture.decide(.keyUp, event, everything: false, shortcut: .standard, held: &held) == .swallow)
  }

  @Test("the shortcut's key up never reaches the other Mac though its modifiers were let go first; a new press does")
  func keyUpAfterModifiers() throws {
    var held: UInt16?
    let pressed = try key(8, flags: [.maskControl, .maskAlternate])
    #expect(KeyCapture.decide(.keyDown, pressed, everything: true, shortcut: controlC, held: &held) == .toggle)
    let bare = try key(8, flags: [])
    bare.type = .keyUp
    #expect(KeyCapture.decide(.keyUp, bare, everything: true, shortcut: controlC, held: &held) == .swallow)
    bare.type = .keyDown
    let down = try #require(Key(code: 8, down: true, modifiers: []))
    let decision = KeyCapture.decide(.keyDown, bare, everything: true, shortcut: controlC, held: &held)
    #expect(decision == .send(down, isPaste: false))
  }

  @Test("held down after its modifiers are let go, the shortcut's key repeats here, never to the other Mac")
  func repeatAfterModifiers() throws {
    var held: UInt16?
    let pressed = try key(8, flags: [.maskControl, .maskAlternate])
    #expect(KeyCapture.decide(.keyDown, pressed, everything: true, shortcut: controlC, held: &held) == .toggle)
    let repeated = try key(8, flags: [])
    repeated.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
    #expect(KeyCapture.decide(.keyDown, repeated, everything: true, shortcut: controlC, held: &held) == .swallow)
  }

  @Test("while watching, the shortcut's key alone goes on to this Mac, down and up")
  func bareKeyWatching() throws {
    var held: UInt16?
    let bare = try key(8, flags: [])
    #expect(KeyCapture.decide(.keyDown, bare, everything: false, shortcut: controlC, held: &held) == .pass)
    bare.type = .keyUp
    #expect(KeyCapture.decide(.keyUp, bare, everything: false, shortcut: controlC, held: &held) == .pass)
  }

  // Needs Accessibility for the test runner: without it no tap can be made at all.
  @Test(
    "with Accessibility turned off during a visit, the capture stops catching keys",
    .enabled(if: AXIsProcessTrusted())
  )
  func accessibilityOff() throws {
    var allowed = true
    let capture = KeyCapture(isAllowed: { allowed }, shortcut: { .standard }, onKey: { _, _ in }, onToggle: {})
    capture.start(everything: false)
    try #require(capture.isCatching)
    allowed = false
    capture.start(everything: false)
    #expect(!capture.isCatching)
  }

  @Test("while watching, every key but the shortcut goes on as usual")
  func watchingPassesTheRest() throws {
    #expect(decide(.keyDown, try key(48, flags: .maskCommand), everything: false) == .pass)
  }

  private func key(_ code: CGKeyCode, flags: CGEventFlags) throws -> CGEvent {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
    event.flags = flags
    return event
  }

  // One event with ⌘Esc as the shortcut, nothing of it held before.
  private func decide(_ type: CGEventType, _ event: CGEvent, everything: Bool) -> KeyCapture.Decision {
    var held: UInt16?
    return KeyCapture.decide(type, event, everything: everything, shortcut: .standard, held: &held)
  }
}
