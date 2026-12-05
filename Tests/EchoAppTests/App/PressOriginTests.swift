import AppKit
import Foundation
import Testing

@testable import EchoApp

struct PressOriginTests {
  // A fresh click of the person's own in the prompt's window, but for what a case changes.
  private func origin(
    _ type: NSEvent.EventType? = .leftMouseUp,
    inWindow: Bool = true,
    age: TimeInterval = 0.01,
    tagged: Bool = false,
    poster: Int64? = 0,
    relayed: Bool = false
  ) -> PressOrigin {
    PressOrigin.of(type: type, inWindow: inWindow, age: age, tagged: tagged, poster: poster, relayed: relayed)
  }

  @Test("only a fresh click or key of the person's own on the prompt counts as theirs")
  func person() {
    #expect(origin() == .person)
    #expect(origin(.keyDown) == .person)
    // An accessibility press runs with no event at all, or finds an old one, or one in another window.
    #expect(origin(nil, inWindow: false, age: 0, poster: nil) == .elsewhere)
    #expect(origin(age: 3) == .elsewhere)
    #expect(origin(age: -1) == .elsewhere)
    #expect(origin(inWindow: false) == .elsewhere)
    #expect(origin(.mouseEntered) == .elsewhere)
    // Posted by another process, by Echo for a viewer, or with no Quartz event behind it.
    #expect(origin(poster: 812) == .elsewhere)
    #expect(origin(tagged: true) == .elsewhere)
    #expect(origin(.keyDown, poster: nil) == .elsewhere)
  }

  @Test("a click Apple's Screen Sharing, Remote Desktop or Universal Control passes on counts as the person's")
  func relayed() {
    #expect(origin(poster: 812, relayed: true) == .person)
    #expect(origin(poster: 812, relayed: false) == .elsewhere)
    // Still only a fresh press in the prompt's own window, and never one Echo posted for a viewer.
    #expect(origin(inWindow: false, poster: 812, relayed: true) == .elsewhere)
    #expect(origin(tagged: true, poster: 812, relayed: true) == .elsewhere)
  }

  @Test("only Apple's own relays count: an ordinary process, or none at all, is not one")
  func notARelay() {
    #expect(!HumanRelay.posted(by: Int64(ProcessInfo.processInfo.processIdentifier)))
    #expect(!HumanRelay.posted(by: 0))
    #expect(!HumanRelay.posted(by: -1))
  }
}
