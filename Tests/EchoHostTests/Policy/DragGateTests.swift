import Foundation
import Testing

@testable import EchoHost

struct DragGateTests {
  private static func named(count: Int = 2, files: Int = 1, promises: Int = 0) -> DragLook.Named {
    DragLook.Named(count: count, files: Array(repeating: URL(filePath: "/d/a"), count: files), promises: promises)
  }

  private static func offered(_ named: DragLook.Named, pressed: Int? = 1, mayControl: Bool = true, locked: Bool = false)
    -> Int?
  {
    DragGate.offered(named, pressed: pressed, mayControl: mayControl, locked: locked)?
      .count
  }

  @Test("a drag begun under the viewer's press is offered, and one from before it, or with no press, never is")
  func onlyUnderThePress() {
    #expect(Self.offered(Self.named(count: 2), pressed: 1) == 1)
    #expect(Self.offered(Self.named(count: 1), pressed: 1) == nil)
    #expect(Self.offered(Self.named(count: 2), pressed: nil) == nil)
  }

  @Test("a drag still as it was at the press is looked for again, and one begun since, or with no press, isn't")
  func lookAgain() {
    #expect(DragGate.mayYetBegin(Self.named(count: 1), pressed: 1))
    #expect(!DragGate.mayYetBegin(Self.named(count: 2), pressed: 1))
    #expect(!DragGate.mayYetBegin(Self.named(count: 1), pressed: nil))
  }

  @Test("a drag naming a promised file, or no file, isn't offered")
  func onlyFiles() {
    #expect(Self.offered(Self.named(promises: 1)) == nil)
    #expect(Self.offered(Self.named(files: 0)) == nil)
  }

  @Test("1 to 64 items are offered, and more aren't")
  func mostItems() {
    #expect(Self.offered(Self.named(files: 64)) == 64)
    #expect(Self.offered(Self.named(files: 65)) == nil)
  }

  @Test("nothing is offered to a Mac that may only watch, or while the screen is locked")
  func onlyWhileControlling() {
    #expect(Self.offered(Self.named(), mayControl: false) == nil)
    #expect(Self.offered(Self.named(), locked: true) == nil)
  }
}
