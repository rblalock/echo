import Foundation
import Testing

@testable import EchoHost

struct PlacementTests {
  private static let projects = URL(filePath: "/Users/x/Projects")
  private static let finder = DropSpot(window: 4, folder: projects)

  @Test("a drop is posted only while controlling, onto the window that was there when the files were let go")
  func posted() {
    let app = DropSpot(window: 9)
    #expect(Placement.first(at: app, now: app, controlling: true) == .post)
    #expect(Placement.first(at: app, now: app, controlling: false) == .reveal)
    #expect(Placement.first(at: app, now: DropSpot(window: 10), controlling: true) == .reveal)
    #expect(Placement.first(at: Self.finder, now: DropSpot(window: 5), controlling: true) == .save(Self.projects))
  }

  @Test("a drop is never posted onto one of Echo's own windows, nor saved through one")
  func neverEcho() {
    let echo = DropSpot(window: 2, isEcho: true)
    #expect(Placement.first(at: echo, now: echo, controlling: true) == .reveal)
  }

  @Test("a drop not taken goes into the folder under the point, else is shown; a point off the screen is shown")
  func instead() {
    #expect(Placement.instead(of: Self.finder) == .save(Self.projects))
    #expect(Placement.instead(of: DropSpot(window: 9)) == .reveal)
    #expect(Placement.instead(of: nil) == .reveal)
    #expect(Placement.first(at: nil, now: nil, controlling: true) == .reveal)
  }
}
