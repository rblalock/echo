import CoreGraphics
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SystemSettingsWindowTests {
  private func entry(owner: pid_t, layer: Int, _ bounds: CGRect) -> [String: Any] {
    [
      kCGWindowOwnerPID as String: owner,
      kCGWindowLayer as String: layer,
      kCGWindowBounds as String: bounds.dictionaryRepresentation,
    ]
  }

  @Test("the largest normal window System Settings owns is its window, never a sheet or another app's")
  func largest() {
    let main = CGRect(x: 100, y: 80, width: 700, height: 600)
    let windows = [
      entry(owner: 7, layer: 0, CGRect(x: 250, y: 120, width: 400, height: 200)),
      entry(owner: 7, layer: 0, main),
      entry(owner: 7, layer: 25, CGRect(x: 0, y: 0, width: 2000, height: 30)),
      entry(owner: 9, layer: 0, CGRect(x: 0, y: 0, width: 1500, height: 900)),
    ]
    #expect(SystemSettingsWindow.largest(in: windows, ownedBy: [7]) == main)
    #expect(SystemSettingsWindow.largest(in: windows, ownedBy: [3]) == nil)
  }

  @Test("window-list bounds turn into AppKit's coordinates")
  func appKit() {
    let bounds = CGRect(x: 100, y: 80, width: 700, height: 600)
    #expect(
      SystemSettingsWindow.appKit(bounds, primaryTop: 1000) == CGRect(x: 100, y: 320, width: 700, height: 600)
    )
  }
}
