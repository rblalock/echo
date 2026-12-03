import CoreGraphics
import EchoLink
import EchoWire
import Testing

@testable import EchoApp

// On the main actor, as the tap is: it reads characters through AppKit.
@MainActor
struct KeyCaptureTests {
  @Test("⌘Tab is caught and sent to the shared Mac, with exactly its modifier")
  func commandTab() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 48, keyDown: true))
    event.flags = .maskCommand
    let key = try #require(Key(code: 48, down: true, modifiers: .command))
    #expect(KeyCapture.decide(.keyDown, event, everything: true) == .send(key, isPaste: false))
  }

  @Test("⌘V is marked as the paste, so what was copied here goes ahead of it")
  func paste() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true))
    event.flags = .maskCommand
    let key = try #require(Key(code: 9, down: true, modifiers: .command))
    #expect(KeyCapture.decide(.keyDown, event, everything: true) == .send(key, isPaste: true))
    event.type = .keyUp
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    #expect(KeyCapture.decide(.keyUp, event, everything: true) == .send(up, isPaste: false))
  }

  @Test("⌘Esc stays this Mac's, to take or give back control, with Caps Lock on too; ⌘⌥Esc and Esc go to the other Mac")
  func takeBack() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true))
    event.flags = [.maskCommand, .maskAlphaShift]
    #expect(KeyCapture.decide(.keyDown, event, everything: true) == .toggle)
    #expect(KeyCapture.isTakeBack(53, [.command, .capsLock]))
    #expect(!KeyCapture.isTakeBack(53, [.command, .option]))
    #expect(!KeyCapture.isTakeBack(53, []))
  }

  @Test("a key Echo posted itself, as when this Mac views itself, is never caught again")
  func ownPost() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
    event.setIntegerValueField(.eventSourceUserData, value: InputTag.value)
    #expect(KeyCapture.decide(.keyDown, event, everything: true) == .pass)
  }

  @Test("a key meant for another app's panel goes to it")
  func otherApp() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
    event.setIntegerValueField(.eventTargetUnixProcessID, value: 1)
    #expect(KeyCapture.decide(.keyDown, event, everything: true) == .pass)
  }

  @Test("a modifier key going down is sent as itself, and a tap macOS turned off is turned back on")
  func modifierAndTimeout() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 55, keyDown: true))
    // Command, with the device-dependent bit of the left Command key.
    event.flags = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x08)
    let key = try #require(Key(code: 55, down: true, modifiers: .command))
    #expect(KeyCapture.decide(.flagsChanged, event, everything: true) == .send(key, isPaste: false))
    #expect(KeyCapture.decide(.tapDisabledByTimeout, event, everything: true) == .resume)
  }

  @Test("⌘Esc switches once as it goes down; its repeats and its key up are swallowed")
  func toggleOnce() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true))
    event.flags = .maskCommand
    #expect(KeyCapture.decide(.keyDown, event, everything: false) == .toggle)
    event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
    #expect(KeyCapture.decide(.keyDown, event, everything: false) == .swallow)
    #expect(KeyCapture.decide(.keyUp, event, everything: false) == .swallow)
  }

  @Test("while watching, every key but ⌘Esc goes on as usual")
  func watchingPassesTheRest() throws {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 48, keyDown: true))
    event.flags = .maskCommand
    #expect(KeyCapture.decide(.keyDown, event, everything: false) == .pass)
  }
}
