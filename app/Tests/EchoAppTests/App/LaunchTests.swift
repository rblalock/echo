import Testing

@testable import EchoApp

@MainActor
struct LaunchTests {
  @Test("a launch at login opens nothing")
  func atLogin() {
    #expect(Launch.opening(atLogin: true, setupDone: true, resumesGuide: false) == .menuBarOnly)
  }

  @Test("a first launch opens Setup alone")
  func firstLaunch() {
    #expect(Launch.opening(atLogin: false, setupDone: false, resumesGuide: false) == .setup)
  }

  @Test("a launch by the person opens the window")
  func byThePerson() {
    #expect(Launch.opening(atLogin: false, setupDone: true, resumesGuide: false) == .window)
  }

  @Test("a reopened copy goes back to the window the guide came from")
  func reopened() {
    #expect(Launch.opening(atLogin: false, setupDone: false, resumesGuide: true) == .guide)
    #expect(Launch.opening(atLogin: false, setupDone: true, resumesGuide: true) == .guide)
  }
}
