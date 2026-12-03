import CoreGraphics
import EchoLink
import Testing

@testable import EchoApp

struct PostedInputGuardTests {
  private func event(tagged: Bool) throws -> CGEvent {
    let event = try #require(CGEvent(source: nil))
    event.setIntegerValueField(.eventSourceUserData, value: tagged ? InputTag.value : 0)
    return event
  }

  @Test("an event Echo posted is dropped on its way into Echo; the person's own passes")
  func drops() throws {
    #expect(PostedInputGuard.decide(.leftMouseDown, try event(tagged: true)) == .drop)
    #expect(PostedInputGuard.decide(.keyDown, try event(tagged: false)) == .pass)
  }

  @Test("a tap macOS turned off is turned back on")
  func resumes() throws {
    #expect(PostedInputGuard.decide(.tapDisabledByTimeout, try event(tagged: false)) == .resume)
    #expect(PostedInputGuard.decide(.tapDisabledByUserInput, try event(tagged: true)) == .resume)
  }
}
