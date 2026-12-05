import AppKit
import Testing

@testable import EchoApp

@MainActor
struct LoginLaunchTests {
  private func openEvent(_ property: OSType?) -> NSAppleEventDescriptor {
    let event = NSAppleEventDescriptor(
      eventClass: kCoreEventClass,
      eventID: kAEOpenApplication,
      targetDescriptor: nil,
      returnID: AEReturnID(kAutoGenerateReturnID),
      transactionID: AETransactionID(kAnyTransactionID)
    )
    if let property {
      event.setParam(NSAppleEventDescriptor(enumCode: property), forKeyword: keyAEPropData)
    }
    return event
  }

  @Test("a login item's open event reads as a launch at login, and a plain open or none doesn't")
  func login() {
    #expect(LoginLaunch.isLogin(openEvent(keyAELaunchedAsLogInItem)))
    #expect(!LoginLaunch.isLogin(openEvent(nil)))
    #expect(!LoginLaunch.isLogin(openEvent(keyAELaunchedAsServiceItem)))
    #expect(!LoginLaunch.isLogin(nil))
  }
}
